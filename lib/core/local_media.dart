/// What a `local` library title carries beside its stream: subtitle renditions
/// and seek-bar preview sheets. Both are found from the master playlist's URL,
/// since the resolve payload announces neither.
library;

import 'download/hls_parser.dart';

/// True for `…/api/local-media/<id>/master.m3u8`.
bool isLocalMediaMaster(String? url) {
  final path = url == null ? null : Uri.tryParse(url)?.path;
  return path != null &&
      RegExp(r'/api/local-media/[^/]+/master\.m3u8$').hasMatch(path);
}

/// A subtitle file the player can load on its own.
///
/// For a local title, the server writes `subs/<id>.vtt` beside each
/// `<id>.m3u8`. For a proxied stream, `fetchStartupPlaylists` lists them.
class ExternalSubtitle {
  const ExternalSubtitle({
    required this.url,
    required this.label,
    this.language,
    this.isDefault = false,
  });

  final String url;
  final String label;
  final String? language;

  /// The one the stream itself says to start on.
  final bool isDefault;
}

List<ExternalSubtitle> localSubtitles(String master, String masterUrl) => [
      for (final r in parseMaster(master, masterUrl).subtitleRenditions)
        if (r.url.endsWith('.m3u8'))
          ExternalSubtitle(
            url: '${r.url.substring(0, r.url.length - 5)}.vtt',
            label: r.name ?? r.language ?? 'Subtitles',
            language: r.language,
          ),
    ];

/// One preview frame: a rectangle of a sprite sheet, valid for a time range.
class ThumbCue {
  const ThumbCue({
    required this.start,
    required this.end,
    required this.url,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  final Duration start;
  final Duration end;
  final String url;
  final int x;
  final int y;
  final int width;
  final int height;
}

String thumbsUrl(String masterUrl) =>
    resolveUri('thumbs/thumbs.vtt', masterUrl);

Duration? _timestamp(String raw) {
  final parts = raw.split(':').map(double.tryParse).toList();
  if (parts.length < 2 || parts.length > 3 || parts.contains(null)) return null;
  var seconds = 0.0;
  for (final part in parts) {
    seconds = seconds * 60 + part!;
  }
  return Duration(milliseconds: (seconds * 1000).round());
}

/// Cues that don't parse are skipped rather than failing the whole file.
List<ThumbCue> parseThumbsVtt(String text, String vttUrl) {
  final cues = <ThumbCue>[];
  final lines = text.replaceAll('\r\n', '\n').split('\n');
  final timing = RegExp(r'^(\S+)\s+-->\s+(\S+)');
  final target = RegExp(r'^(.+?)#xywh=(\d+),(\d+),(\d+),(\d+)$');
  for (var i = 0; i + 1 < lines.length; i++) {
    final t = timing.firstMatch(lines[i]);
    if (t == null) continue;
    final m = target.firstMatch(lines[i + 1].trim());
    final start = _timestamp(t.group(1)!);
    final end = _timestamp(t.group(2)!);
    if (m == null || start == null || end == null) continue;
    cues.add(ThumbCue(
      start: start,
      end: end,
      url: resolveUri(m.group(1)!, vttUrl),
      x: int.parse(m.group(2)!),
      y: int.parse(m.group(3)!),
      width: int.parse(m.group(4)!),
      height: int.parse(m.group(5)!),
    ));
  }
  return cues;
}

/// The last cue starting at or before [at]; cues are in time order.
ThumbCue? thumbAt(List<ThumbCue> cues, Duration at) {
  if (cues.isEmpty) return null;
  var found = cues.first;
  for (final cue in cues) {
    if (cue.start > at) break;
    found = cue;
  }
  return found;
}
