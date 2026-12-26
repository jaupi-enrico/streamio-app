import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:streamio/features/watch/startup_playlists.dart';

/// A mistake here is a title that won't play, or one that silently went back
/// to opening slowly.
void main() {
  late HttpServer server;
  late Directory folder;
  late Map<String, String> files;
  late List<String> asked;

  const media = '#EXTM3U\n'
      '#EXT-X-KEY:METHOD=AES-128,URI="cast-proxy?url=key",IV=0x01\n'
      '#EXTINF:4,\ncast-proxy?url=s0\n#EXT-X-ENDLIST\n';

  setUp(() async {
    folder = Directory(
        '${(await Directory.systemTemp.createTemp('playlists')).path}/x');
    asked = [];
    files = {
      'master': '#EXTM3U\n'
          '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",URI="cast-proxy?url=audio",NAME="Italian"\n'
          '#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="s",URI="cast-proxy?url=subs",NAME="Italian",LANGUAGE="ita",DEFAULT=YES\n'
          '#EXT-X-STREAM-INF:BANDWIDTH=1,SUBTITLES="s",AUDIO="a"\ncast-proxy?url=video\n',
      'audio': media,
      'video': media,
      'key': 'k' * 16,
    };
    server = await HttpServer.bind('127.0.0.1', 0);
    server.listen((request) {
      final name = request.uri.queryParameters['url']!;
      asked.add(name);
      final body = files[name];
      if (body == null) request.response.statusCode = 503;
      request.response
        ..write(body ?? '')
        ..close();
    });
  });
  tearDown(() async {
    await server.close(force: true);
    await folder.parent.delete(recursive: true);
  });

  String base() => 'http://127.0.0.1:${server.port}/streamio/api/cast-proxy';
  Future<StartupPlaylists?> run() => fetchStartupPlaylists('${base()}?url=master', folder);

  test('playlists and key are local, segments are not', () async {
    final master = await File((await run())!.master).readAsString();
    expect(master, contains('URI="r0.m3u8",NAME="Italian"'));
    expect(master, contains('\nr1.m3u8\n'));

    final video = await File('${folder.path}/r1.m3u8').readAsString();
    expect(
        video,
        contains('URI="data:application/octet-stream;base64,'
            '${base64Encode(utf8.encode('k' * 16))}",IV=0x01'));
    expect(video, contains('\n${base()}?url=s0\n'));
    expect(asked..sort(), ['audio', 'key', 'master', 'video']);
  });

  test('subtitles are listed, and neither opened nor left to libmpv', () async {
    final startup = (await run())!;
    expect(await File(startup.master).readAsString(),
        isNot(contains('SUBTITLES')));
    final subtitle = startup.subtitles.single;
    expect(subtitle.url, '${base()}?url=subs');
    expect(subtitle.label, 'Italian');
    expect(subtitle.language, 'ita');
    expect(subtitle.isDefault, isTrue);
    expect(asked, isNot(contains('subs')));
  });

  test('a subtitle playlist gives its one file, or itself', () async {
    final url = '${base()}?url=subs';
    files['subs'] = '#EXTM3U\n#EXTINF:9,\ncast-proxy?url=vtt\n#EXT-X-ENDLIST\n';
    expect(await subtitleFileUrl(url), '${base()}?url=vtt');
    files['subs'] = '#EXTM3U\n#EXTINF:9,\na\n#EXTINF:9,\nb\n#EXT-X-ENDLIST\n';
    expect(await subtitleFileUrl(url), url);
    files.remove('subs');
    expect(await subtitleFileUrl(url), url);
  });

  test('a live playlist stays on the server', () async {
    files['video'] = media.replaceFirst('#EXT-X-ENDLIST\n', '');
    final master = await File((await run())!.master).readAsString();
    expect(master, contains('\n${base()}?url=video\n'));
  });

  test('any failure hands back nothing', () async {
    files.remove('key');
    expect(await run(), isNull);
    files['master'] = media; // a media playlist, not a master
    expect(await run(), isNull);
  });
}
