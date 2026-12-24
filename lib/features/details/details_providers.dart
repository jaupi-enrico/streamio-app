import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/models.dart';
import '../../core/progress_overlay.dart';
import '../../state/api_providers.dart';
import '../../state/auth_providers.dart';

typedef ShowRef = ({String provider, String showId});
typedef SeasonEpisodesArgs = ({String provider, String seasonId});

final showDetailsProvider =
    FutureProvider.autoDispose.family<Show?, ShowRef>((ref, args) async {
  return ref.watch(contentApiProvider).showDetails(args.showId, provider: args.provider);
});

final seasonEpisodesProvider = FutureProvider.autoDispose
    .family<List<Episode>, SeasonEpisodesArgs>((ref, args) async {
  return ref.watch(contentApiProvider).episodes(args.seasonId, provider: args.provider);
});

typedef NextEpisodeArgs = ({String provider, String showId, String episodeId});

/// Every episode of a show in play order, flattened across season boundaries
/// (specials — season 0 — sort last). Empty for a movie.
///
/// Shared by [nextEpisodeProvider] and by the Chromecast payload, which sends
/// this list to the receiver so it can advance episodes on its own after the
/// app goes away.
final flatEpisodesProvider =
    FutureProvider.autoDispose.family<List<Episode>, ShowRef>((ref, args) async {
  final show = await ref
      .watch(showDetailsProvider((provider: args.provider, showId: args.showId)).future);
  if (show is! TvShow) return const [];

  final sortedSeasons = List<Season>.of(show.seasons)
    ..sort((a, b) {
      if (a.number == 0) return 1;
      if (b.number == 0) return -1;
      return a.number.compareTo(b.number);
    });

  final api = ref.watch(contentApiProvider);
  // A title served from a backup lists its seasons under the backup's ids.
  final provider = show.servedFrom?.provider ?? args.provider;
  final allEpisodes = <Episode>[];
  for (final season in sortedSeasons) {
    final episodes = season.episodes.isNotEmpty
        ? season.episodes
        : await api.episodes(season.id, provider: provider);
    final sorted = List<Episode>.of(episodes)..sort((a, b) => a.number.compareTo(b.number));
    for (final episode in sorted) {
      episode.season = season;
      allEpisodes.add(episode);
    }
  }
  return allEpisodes;
});

/// The episode after [NextEpisodeArgs.episodeId] in show order, across season
/// boundaries — the same flatten `TvShow.episodeToWatch` uses, but anchored
/// on a specific episode rather than watch history. Powers the player's
/// autoplay-next-episode prompt; null for the finale, a movie, or an id it
/// doesn't recognize.
final nextEpisodeProvider =
    FutureProvider.autoDispose.family<Episode?, NextEpisodeArgs>((ref, args) async {
  final allEpisodes = await ref.watch(
      flatEpisodesProvider((provider: args.provider, showId: args.showId)).future);

  final index = allEpisodes.indexWhere((e) => e.id == args.episodeId);
  if (index == -1 || index + 1 >= allEpisodes.length) return null;
  return allEpisodes[index + 1];
});

/// Whether this title is in the user's watchlist. There's no per-item
/// watchlist endpoint (unlike favorites), so it's derived from the list.
final inWatchlistProvider =
    FutureProvider.autoDispose.family<bool, ShowRef>((ref, args) async {
  if (!ref.watch(isSignedInProvider)) return false;
  final entries = await ref.watch(accountApiProvider).watchlist();
  return entries.any((e) => e.provider == args.provider && e.showId == args.showId);
});

final isFavoriteProvider =
    FutureProvider.autoDispose.family<bool, ShowRef>((ref, args) async {
  if (!ref.watch(isSignedInProvider)) return false;
  return ref.watch(accountApiProvider).isFavorite(args.provider, args.showId);
});

/// The user's own 1–10 rating, or null if they haven't rated it.
final myRatingProvider =
    FutureProvider.autoDispose.family<double?, ShowRef>((ref, args) async {
  if (!ref.watch(isSignedInProvider)) return null;
  return ref.watch(accountApiProvider).rating(args.provider, args.showId);
});

/// The other side of a backup pair for a title: where it was saved when it is
/// being served from a backup, otherwise whatever the server has paired it
/// with. Null for almost every title.
Future<ShowRef?> _counterpartOf(Ref ref, ShowRef saved, Show? show) async {
  if (show?.servedFrom != null) return saved;
  return ref
      .watch(accountApiProvider)
      .counterpart(saved.provider, saved.showId);
}

/// Every episode's progress for one show, keyed by the ids it is *played*
/// under, with the other side of a backup pair laid over it.
final showProgressProvider = FutureProvider.autoDispose
    .family<Map<String, HistoryEntry>, ShowRef>((ref, args) async {
  if (!ref.watch(isSignedInProvider)) return const {};
  final api = ref.watch(accountApiProvider);
  final show = await ref.watch(showDetailsProvider(args).future);
  final served = show?.servedFrom;
  final play = served == null
      ? args
      : (provider: served.provider, showId: served.showId);

  final own = {
    for (final row in await api.showProgress(play.provider, play.showId))
      if (row.episodeId != null) row.episodeId!: row,
  };
  final other = await _counterpartOf(ref, args, show);
  if (other == null) return own;

  final rows = await api.showProgress(other.provider, other.showId);
  if (rows.isEmpty) return own;
  final episodes = await ref.watch(flatEpisodesProvider(play).future);
  return overlayProgress(own, rows, [
    for (final e in episodes)
      (id: e.id, season: e.season?.number, episode: e.number),
  ]);
});

/// A movie's resume point: the newer of the two sides of a backup pair.
final movieProgressProvider = FutureProvider.autoDispose
    .family<HistoryEntry?, ShowRef>((ref, args) async {
  if (!ref.watch(isSignedInProvider)) return null;
  final api = ref.watch(accountApiProvider);
  final show = await ref.watch(showDetailsProvider(args).future);
  final served = show?.servedFrom;

  final own = await api.progress(
      provider: served?.provider ?? args.provider,
      showId: served?.showId ?? args.showId);
  final other = await _counterpartOf(ref, args, show);
  if (other == null) return own;

  final theirs =
      await api.progress(provider: other.provider, showId: other.showId);
  if (theirs == null) return own;
  if (own == null) return theirs;
  return isNewer(theirs.watchedAt, own.watchedAt) ? theirs : own;
});
