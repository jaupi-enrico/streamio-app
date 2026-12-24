/// Watch progress shared between a source and its backup — the port of
/// `overlayProgress()` in `../web/frontend/src/pages/watch/logic/episodes.ts`.
///
/// The two sides number their episodes with different ids, so a row from the
/// other side is matched by its "S{season}E{episode}" label. Read-only: nothing
/// here is ever written back under the other source.
library;

import 'models/models.dart';

/// The label history rows are written with. Unpadded, because it is also the
/// key the web player matches on.
String episodeCode(int? season, int episode) =>
    '${season != null ? 'S$season' : ''}E$episode';

/// A stored label as it should be shown: "S?E12" is just "E12".
String displayEpisodeLabel(String label) => label.replaceFirst('S?', '');

/// Season/episode numbers out of a stored label. Tolerates the zero-padded
/// "S01E02" older app releases wrote and a source with no season ("S?E3").
({int? season, int episode})? parseEpisodeCode(String? label) {
  final match = RegExp(r'^(?:S([^E]*))?E(\d+)$', caseSensitive: false)
      .firstMatch(label?.trim() ?? '');
  if (match == null) return null;
  return (
    season: int.tryParse(match.group(1) ?? ''),
    episode: int.parse(match.group(2)!),
  );
}

/// True when [a] is strictly later than [b]; false if either is missing.
bool isNewer(DateTime? a, DateTime? b) =>
    a != null && b != null && a.isAfter(b);

/// [own] (keyed by episode id) with the other side's [others] laid over it.
/// Where both have an entry the more recently watched one wins.
///
/// A label that names no episode here falls back to the episode number alone,
/// but only when that number belongs to exactly one episode of the show.
Map<String, HistoryEntry> overlayProgress(
  Map<String, HistoryEntry> own,
  Iterable<HistoryEntry> others,
  List<({String id, int? season, int episode})> episodes,
) {
  final merged = Map<String, HistoryEntry>.of(own);
  for (final row in others) {
    final code = parseEpisodeCode(row.episodeLabel);
    if (code == null) continue;

    var matches = episodes
        .where((e) => e.episode == code.episode && e.season == code.season)
        .toList();
    if (matches.isEmpty) {
      matches = episodes.where((e) => e.episode == code.episode).toList();
    }
    if (matches.length != 1) continue;

    final id = matches.single.id;
    final mine = merged[id];
    if (mine != null && !isNewer(row.watchedAt, mine.watchedAt)) continue;
    merged[id] = row;
  }
  return merged;
}
