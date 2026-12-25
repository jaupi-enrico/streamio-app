import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../core/download/hls_parser.dart' show resolveUri;

/// Fetches a proxied HLS stream's playlists and keys for libmpv, and writes a
/// copy into [directory] for it to open instead. Returns the master's path, or
/// null if anything went wrong, in which case the stream's own URL still plays.
///
/// FFmpeg does this itself one request at a time, each on a new connection and
/// uncompressed. A film's playlist is some 600 KB of proxied segment URLs and
/// there is one per quality and audio language, so over Wi-Fi that alone took
/// longer than the video. Here they arrive together, gzipped to a few KB.
///
/// Segments still come from the server. So do live playlists, which have to be
/// re-read, and subtitles, which playback doesn't wait for.
Future<String?> fetchStartupPlaylists(
  String masterUrl,
  Directory directory, {
  Duration timeout = const Duration(seconds: 4),
}) async {
  final client = HttpClient()..connectionTimeout = timeout;

  Future<(List<int>, String)> fetch(String url) async {
    final request = await client.getUrl(Uri.parse(url));
    final response = await request.close();
    if (response.statusCode != 200) {
      throw HttpException('status ${response.statusCode}');
    }
    final body = BytesBuilder(copy: false);
    await response.forEach(body.add);
    final last = response.redirects.lastOrNull?.location;
    return (
      body.takeBytes(),
      last == null ? url : Uri.parse(url).resolveUri(last).toString(),
    );
  }

  try {
    return await () async {
      final (masterBytes, masterBase) = await fetch(masterUrl);
      final master = utf8.decode(masterBytes);
      if (!master.contains('#EXT-X-STREAM-INF')) return null;
      await directory.create(recursive: true);

      final keys = <String, Future<String>>{};
      Future<String> localKey(String url) => keys[url] ??= () async {
            final (bytes, _) = await fetch(url);
            return 'data:application/octet-stream;base64,${base64Encode(bytes)}';
          }();

      var count = 0;
      Future<String> localPlaylist(String url) async {
        final name = 'r${count++}.m3u8';
        final (bytes, base) = await fetch(url);
        final playlist = utf8.decode(bytes);
        if (!playlist.startsWith('#EXTM3U')) {
          throw const FormatException('not a playlist');
        }
        if (!playlist.contains('#EXT-X-ENDLIST')) return url;
        await File('${directory.path}/$name').writeAsString(
            await rewritePlaylist(playlist, (uri, line) async {
          final absolute = resolveUri(uri, base);
          if (line.startsWith('#EXT-X-KEY') &&
              line.contains('METHOD=AES-128')) {
            return await localKey(absolute);
          }
          return absolute;
        }));
        return name;
      }

      final path = '${directory.path}/master.m3u8';
      await File(path)
          .writeAsString(await rewritePlaylist(master, (uri, line) async {
        final absolute = resolveUri(uri, masterBase);
        final opened = !line.startsWith('#') ||
            (line.startsWith('#EXT-X-MEDIA:') && line.contains('TYPE=AUDIO'));
        return opened ? await localPlaylist(absolute) : absolute;
      }));
      return path;
    }()
        .timeout(timeout);
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

final _uriAttribute = RegExp('URI="([^"]+)"');

/// Replaces every URI in a playlist, bare or in a `URI="…"` attribute. All the
/// replacements are looked up at once.
Future<String> rewritePlaylist(
  String playlist,
  FutureOr<String> Function(String uri, String line) replace,
) async {
  final lines = const LineSplitter().convert(playlist);
  final rewritten = await Future.wait([
    for (final raw in lines)
      () async {
        final line = raw.trim();
        if (line.isEmpty) return line;
        if (!line.startsWith('#')) return await replace(line, line);
        final match = _uriAttribute.firstMatch(line);
        if (match == null) return line;
        final uri = await replace(match[1]!, line);
        return line.replaceRange(match.start, match.end, 'URI="$uri"');
      }(),
  ]);
  return '${rewritten.join('\n')}\n';
}
