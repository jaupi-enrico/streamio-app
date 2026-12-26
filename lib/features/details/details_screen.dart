import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models/models.dart';
import '../../core/progress_overlay.dart';
import '../../shared/tv.dart';
import '../../shared/widgets/async_states.dart';
import '../../shared/widgets/tv_focusable.dart';
import '../../state/api_providers.dart';
import '../../state/auth_providers.dart';
import '../../state/core_providers.dart';
import '../../state/preferences_provider.dart';
import '../downloads/download_sheet.dart';
import '../social/playlist_sheet.dart';
import '../social/share_sheet.dart';
import 'details_providers.dart';
import 'episode_filter.dart';
import '../../shared/theme/app_colors.dart';

/// `details.html` / `details.js`: artwork, metadata, cast, the library
/// actions (watchlist / favorite / rating / share / watch party), a per-season
/// episode list, and the download buttons.
class DetailsScreen extends ConsumerStatefulWidget {
  const DetailsScreen(
      {super.key, required this.provider, required this.showId});

  final String provider;
  final String showId;

  @override
  ConsumerState<DetailsScreen> createState() => _DetailsScreenState();
}

class _DetailsScreenState extends ConsumerState<DetailsScreen> {
  int _selectedSeasonIndex = 0;
  String _episodeQuery = '';

  /// The viewer's choice on this page, over the `episode_layout` preference.
  bool? _compact;

  /// Past this many episodes "Auto" means the grid, as on the web.
  static const _compactThreshold = 60;

  /// The entry this page was opened on. Library actions belong to it.
  ShowRef get _showRef => (provider: widget.provider, showId: widget.showId);

  /// What gets listed, played and downloaded: the same entry, except when the
  /// server answered from a backup source.
  ShowRef get _playRef {
    final served = ref.read(showDetailsProvider(_showRef)).value?.servedFrom;
    return served == null
        ? _showRef
        : (provider: served.provider, showId: served.showId);
  }

  void _play(
    String id, {
    required String contentType,
    String? title,
    String? episodeLabel,
    int? startSeconds,
  }) {
    final query = {
      'contentType': contentType,
      'showId': _playRef.showId,
      if (title != null) 'title': title,
      if (episodeLabel != null) 'episodeLabel': episodeLabel,
      if (startSeconds != null && startSeconds > 0) 't': '$startSeconds',
    };
    context.push(
        '/watch/${_playRef.provider}/${Uri.encodeComponent(id)}?${Uri(queryParameters: query).query}');
  }

  Future<void> _requireSignIn(Future<void> Function() action) async {
    if (!ref.read(isSignedInProvider)) {
      showToast(context, 'Sign in to use your library.', isError: true);
      context.push('/login');
      return;
    }
    await action();
  }

  Future<void> _toggleWatchlist() => _requireSignIn(() async {
        final api = ref.read(accountApiProvider);
        final inList = ref.read(inWatchlistProvider(_showRef)).value ?? false;
        final ok = await runGuarded(
          context,
          () => inList
              ? api.removeFromWatchlist(widget.provider, widget.showId)
              : api.addToWatchlist(widget.provider, widget.showId),
          successMessage:
              inList ? 'Removed from watchlist' : 'Added to watchlist',
        );
        if (ok) ref.invalidate(inWatchlistProvider(_showRef));
      });

  Future<void> _toggleFavorite() => _requireSignIn(() async {
        final api = ref.read(accountApiProvider);
        final isFavorite =
            ref.read(isFavoriteProvider(_showRef)).value ?? false;
        final ok = await runGuarded(
          context,
          () => isFavorite
              ? api.removeFavorite(widget.provider, widget.showId)
              : api.addFavorite(widget.provider, widget.showId),
          successMessage:
              isFavorite ? 'Removed from favorites' : 'Added to favorites',
        );
        if (ok) ref.invalidate(isFavoriteProvider(_showRef));
      });

  Future<void> _rate() => _requireSignIn(() async {
        final current = ref.read(myRatingProvider(_showRef)).value;
        final picked = await showModalBottomSheet<int>(
          context: context,
          builder: (context) => _RatingSheet(current: current?.round()),
        );
        if (picked == null || !mounted) return;

        final api = ref.read(accountApiProvider);
        final ok = await runGuarded(
          context,
          () => picked == 0
              ? api.deleteRating(widget.provider, widget.showId)
              : api.setRating(widget.provider, widget.showId, picked),
          successMessage: picked == 0 ? 'Rating removed' : 'Rated $picked/10',
        );
        if (ok) ref.invalidate(myRatingProvider(_showRef));
      });

  Future<void> _share(String title) => _requireSignIn(() async {
        await showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (context) => ShareSheet(
            provider: widget.provider,
            showId: widget.showId,
            title: title,
          ),
        );
      });

  /// Creates a room for this title and deep-links into the player with it —
  /// the same flow as the "Watch Party" button on `details.html`.
  Future<void> _startWatchParty(Show show) => _requireSignIn(() async {
        final episodeId = show is TvShow ? show.episodeToWatch?.id : null;
        final contentType = show is TvShow ? 'episode' : 'movie';

        try {
          final play = _playRef;
          final room = await ref.read(roomsApiProvider).create(
                provider: play.provider,
                showId: play.showId,
                episodeId: episodeId,
                contentType: contentType,
              );
          if (!mounted) return;

          final playbackId = episodeId ?? play.showId;
          final query = {
            'contentType': contentType,
            'showId': play.showId,
            'title': show.title,
            'room': room.code,
          };
          context.push(
              '/watch/${play.provider}/${Uri.encodeComponent(playbackId)}?${Uri(queryParameters: query).query}');
        } catch (err) {
          if (mounted) {
            showToast(context, ErrorState.messageFor(err), isError: true);
          }
        }
      });

  Future<void> _download(String contentId, String contentType, String title,
      {String? episodeLabel}) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => DownloadSheet(
        provider: _playRef.provider,
        showId: _playRef.showId,
        contentId: contentId,
        contentType: contentType,
        title: title,
        episodeLabel: episodeLabel,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final detailsAsync = ref.watch(showDetailsProvider(_showRef));

    return Scaffold(
      body: detailsAsync.when(
        loading: () => const LoadingState(),
        error: (error, _) => ErrorState(
          error: error,
          onRetry: () => ref.invalidate(showDetailsProvider(_showRef)),
        ),
        data: (show) {
          if (show == null) {
            return const EmptyState(message: 'This title could not be found.');
          }
          if (show is Movie) return _movieBody(show);
          if (show is TvShow) return _tvShowBody(show);
          return const EmptyState(message: 'Unsupported content type.');
        },
      ),
    );
  }

  // ── Movie ─────────────────────────────────────────────────

  Widget _movieBody(Movie movie) {
    final progress = ref.watch(movieProgressProvider(_showRef)).value;
    final resumeAt =
        progress == null || progress.completed ? 0 : progress.progressSeconds;

    return CustomScrollView(
      slivers: [
        _header(banner: movie.banner ?? movie.poster, title: movie.title),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _servedFromNote(movie),
                _metaLine(
                  year: movie.released?.year,
                  runtime: movie.runtime,
                  rating: movie.rating,
                  quality: movie.quality,
                ),
                const SizedBox(height: 16),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          autofocus: isTv(context),
                          onPressed: () => _play(
                            movie.id,
                            contentType: 'movie',
                            title: movie.title,
                            startSeconds: resumeAt,
                          ),
                          icon: const Icon(Icons.play_arrow),
                          label: Text(resumeAt > 0 ? 'Resume' : 'Play'),
                          style: FilledButton.styleFrom(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 14)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      IconButton.filledTonal(
                        onPressed: () =>
                            _download(movie.id, 'movie', movie.title),
                        icon: const Icon(Icons.download_outlined),
                        tooltip: 'Download for offline',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _actionRow(movie),
                const SizedBox(height: 16),
                if (movie.overview != null)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: Text(movie.overview!),
                  ),
                const SizedBox(height: 14),
                _genreChips(movie.genres),
                _peopleSection('Cast', movie.cast),
                _peopleSection('Directed by', movie.directors),
                _recommendations(movie.recommendations),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── TV show ───────────────────────────────────────────────

  Widget _tvShowBody(TvShow tvShow) {
    final seasons = tvShow.seasons;
    final selectedSeason = seasons.isNotEmpty
        ? seasons[_selectedSeasonIndex.clamp(0, seasons.length - 1)]
        : null;
    // A series not started yet usually arrives without its episodes, leaving
    // nothing to resume and so no Play button for a remote to land on. Fetch
    // the first season's and offer its first.
    final first = tvShow.episodeToWatch != null
        ? null
        : seasons.where((s) => s.number > 0).firstOrNull;
    final firstEpisode = first == null
        ? null
        : first.episodes.firstOrNull ??
            ref
                .watch(seasonEpisodesProvider(
                    (provider: _playRef.provider, seasonId: first.id)))
                .value
                ?.firstOrNull;
    final next = tvShow.episodeToWatch ?? firstEpisode;
    final nextSeason = tvShow.episodeToWatch == null ? first : null;

    return CustomScrollView(
      slivers: [
        _header(banner: tvShow.banner ?? tvShow.poster, title: tvShow.title),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _servedFromNote(tvShow),
                _metaLine(
                  year: tvShow.released?.year,
                  runtime: tvShow.runtime,
                  rating: tvShow.rating,
                  quality: tvShow.quality,
                  seasons: seasons.length,
                ),
                const SizedBox(height: 16),
                if (next != null)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: FilledButton.icon(
                      autofocus: isTv(context),
                      onPressed: () => _play(
                        next.id,
                        contentType: 'episode',
                        title: tvShow.title,
                        episodeLabel:
                            _episodeLabel(next, season: nextSeason),
                      ),
                      icon: const Icon(Icons.play_arrow),
                      label: Text(
                          'Play ${_episodeLabel(next, season: nextSeason)}'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                _actionRow(tvShow),
                const SizedBox(height: 16),
                if (tvShow.overview != null)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: Text(tvShow.overview!),
                  ),
                const SizedBox(height: 14),
                _genreChips(tvShow.genres),
                if (seasons.isNotEmpty) _episodeTools(selectedSeason!),
                if (seasons.length > 1) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 40,
                    child: FocusTraversalGroup(
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: seasons.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (context, i) => ChoiceChip(
                          label: Text(seasons[i].title ??
                              'Season ${seasons[i].number}'),
                          selected: i == _selectedSeasonIndex,
                          onSelected: (_) =>
                              setState(() => _selectedSeasonIndex = i),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (selectedSeason != null)
          _EpisodesSliver(
            provider: _playRef.provider,
            saved: _showRef,
            season: selectedSeason,
            query: _episodeQuery,
            compact: _isCompact(selectedSeason),
            onPlay: (episode, resumeAt) => _play(
              episode.id,
              contentType: 'episode',
              title: tvShow.title,
              episodeLabel: _episodeLabel(episode, season: selectedSeason),
              startSeconds: resumeAt,
            ),
            onDownload: (episode) => _download(
              episode.id,
              'episode',
              tvShow.title,
              episodeLabel: _episodeLabel(episode, season: selectedSeason),
            ),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _peopleSection('Cast', tvShow.cast),
                _recommendations(tvShow.recommendations),
              ],
            ),
          ),
        ),
      ],
    );
  }

  bool _isCompact(Season season) {
    final layout = ref.watch(appPreferencesProvider).episodeLayout;
    return _compact ??
        (layout == 'compact' ||
            (layout == 'auto' && season.episodes.length > _compactThreshold));
  }

  Widget _episodeTools(Season season) {
    final compact = _isCompact(season);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          Expanded(
            child: EpisodeSearchField(
                onChanged: (v) => setState(() => _episodeQuery = v)),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: Icon(compact ? Icons.view_agenda_outlined : Icons.grid_view),
            tooltip: compact ? 'Show as cards' : 'Show as a grid',
            onPressed: () => setState(() => _compact = !compact),
          ),
        ],
      ),
    );
  }

  Future<void> _openTrailer(String url) async {
    final uri = Uri.tryParse(url);
    var opened = false;
    if (uri != null && (uri.isScheme('http') || uri.isScheme('https'))) {
      try {
        opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {
        // A TV box often has nothing that can open it.
      }
    }
    if (!opened && mounted) {
      showToast(context, 'Couldn\'t open the trailer.', isError: true);
    }
  }

  static String _episodeLabel(Episode episode, {Season? season}) {
    final seasonNumber = season?.number ?? episode.season?.number;
    return episodeCode(seasonNumber, episode.number);
  }

  // ── Shared pieces ─────────────────────────────────────────

  Widget _header({String? banner, required String title}) {
    final ground = Theme.of(context).scaffoldBackgroundColor;
    return SliverAppBar(
      expandedHeight:
          (MediaQuery.sizeOf(context).height * 0.62).clamp(300.0, 600.0),
      pinned: true,
      flexibleSpace: Builder(builder: (context) {
        // 0 expanded, 1 collapsed: the title starts on the content's margin
        // and moves clear of the back button as the header closes.
        final bar = context
            .dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>()!;
        final closed = ((bar.maxExtent - bar.currentExtent) /
                (bar.maxExtent - bar.minExtent))
            .clamp(0.0, 1.0);
        return FlexibleSpaceBar(
          expandedTitleScale: 1.6,
          // Parallax would push the fade out of view and leave a hard edge.
          collapseMode: CollapseMode.pin,
          titlePadding:
              EdgeInsetsDirectional.fromSTEB(16 + 40 * closed, 0, 16, 14),
          title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
          background: Stack(
            fit: StackFit.expand,
            children: [
              if (banner != null)
                CachedNetworkImage(
                  imageUrl: banner,
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                  errorWidget: (_, __, ___) =>
                      Container(color: AppColors.raised),
                )
              else
                Container(color: AppColors.raised),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    // Dark at the top too, so the back arrow and status bar
                    // read over a bright banner.
                    colors: [
                      Colors.black54,
                      Colors.transparent,
                      Colors.transparent,
                      ground,
                    ],
                    stops: const [0, 0.25, 0.5, 1],
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }

  Widget _metaLine({
    int? year,
    int? runtime,
    double? rating,
    String? quality,
    int? seasons,
  }) {
    final parts = <String>[
      if (year != null) '$year',
      if (seasons != null && seasons > 0)
        '$seasons season${seasons == 1 ? '' : 's'}',
      if (runtime != null && runtime > 0) '$runtime min',
      if (quality != null && quality.isNotEmpty) quality,
    ];

    return Row(
      children: [
        if (rating != null) ...[
          const Icon(Icons.star, size: 16, color: AppColors.star),
          const SizedBox(width: 4),
          Text(rating.toStringAsFixed(1)),
          if (parts.isNotEmpty) const SizedBox(width: 12),
        ],
        Expanded(
          child: Text(
            parts.join(' · '),
            style: TextStyle(color: Theme.of(context).hintColor),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  /// Says where a blocked source's title is actually coming from.
  Widget _servedFromNote(Show show) {
    final served = show.servedFrom;
    if (served == null) return const SizedBox.shrink();
    final label = ref
        .watch(providerCatalogProvider)
        .value
        ?.providers
        .where((p) => p.name == served.provider)
        .firstOrNull
        ?.displayName;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Chip(
        avatar: const Icon(Icons.swap_horiz, size: 18),
        label: Text('Served from ${label ?? served.provider}'),
      ),
    );
  }

  Widget _actionRow(Show show) {
    final inWatchlist = ref.watch(inWatchlistProvider(_showRef)).value ?? false;
    final isFavorite = ref.watch(isFavoriteProvider(_showRef)).value ?? false;
    final myRating = ref.watch(myRatingProvider(_showRef)).value;

    final trailer = switch (show) {
      Movie(:final trailer) => trailer,
      TvShow(:final trailer) => trailer,
      _ => null,
    };

    return FocusTraversalGroup(
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          runSpacing: 4,
          children: [
            // A TV box has no browser to hand it to.
            if (trailer != null && trailer.isNotEmpty && !isTv(context))
              _ActionButton(
                icon: Icons.movie_outlined,
                label: 'Trailer',
                onTap: () => _openTrailer(trailer),
              ),
            _ActionButton(
              icon: inWatchlist ? Icons.bookmark : Icons.bookmark_border,
              label: inWatchlist ? 'In list' : 'Watchlist',
              active: inWatchlist,
              onTap: _toggleWatchlist,
            ),
            _ActionButton(
              icon: isFavorite ? Icons.favorite : Icons.favorite_border,
              label: 'Favorite',
              active: isFavorite,
              onTap: _toggleFavorite,
            ),
            _ActionButton(
              icon: Icons.playlist_add,
              label: 'Playlist',
              onTap: () => _requireSignIn(() =>
                  showPlaylistSheet(context, widget.provider, widget.showId)),
            ),
            _ActionButton(
              icon: myRating != null ? Icons.star : Icons.star_border,
              label: myRating != null ? '${myRating.round()}/10' : 'Rate',
              active: myRating != null,
              onTap: _rate,
            ),
            _ActionButton(
              icon: Icons.ios_share,
              label: 'Share',
              onTap: () => _share(show.title),
            ),
            _ActionButton(
              icon: Icons.groups_outlined,
              label: 'Watch party',
              onTap: () => _startWatchParty(show),
            ),
          ],
        ),
      ),
    );
  }

  Widget _genreChips(List<Genre> genres) {
    if (genres.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final genre in genres)
          ActionChip(
            label: Text(genre.name),
            // `go`, not `push`: /catalog lives inside the tabbed ShellRoute and
            // the shell is already below us in the stack. Pushing it would put
            // a second ShellRouteMatch in the root navigator — both carry the
            // same page key (the ShellRoute's hashCode), which trips
            // Navigator's duplicate-page-key assert.
            onPressed: () =>
                context.go('/catalog?genre=${Uri.encodeComponent(genre.id)}'),
          ),
      ],
    );
  }

  Widget _peopleSection(String title, List<People> people) {
    if (people.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          SizedBox(
            height: 128,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: people.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, i) {
                final person = people[i];
                return SizedBox(
                  width: 76,
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 32,
                        backgroundColor: AppColors.raised,
                        backgroundImage: person.image != null
                            ? CachedNetworkImageProvider(person.image!)
                            : null,
                        child: person.image == null
                            ? const Icon(Icons.person, color: Colors.white24)
                            : null,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        person.name,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _recommendations(List<Show> shows) {
    if (shows.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('More like this',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 2),
          SizedBox(
            // Room for the focused card's scale and ring.
            height: 216,
            child: FocusTraversalGroup(
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                itemCount: shows.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, i) {
                  final show = shows[i];
                  return SizedBox(
                    width: 110,
                    child: TvFocusable(
                      // replace(), not push(): following recommendations
                      // shouldn't build an unbounded back stack of details pages.
                      //
                      // The provider this page was opened with, not
                      // `show.providerName` — see the note on
                      // `HomeScreen._openDetails`. A recommendation always
                      // comes from the same provider as its parent anyway.
                      onTap: () => context.replace(
                          '/details/${_playRef.provider}/${Uri.encodeComponent(show.id)}'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: show.poster != null
                                  ? CachedNetworkImage(
                                      imageUrl: show.poster!,
                                      fit: BoxFit.cover,
                                      width: double.infinity,
                                      errorWidget: (_, __, ___) =>
                                          Container(color: AppColors.raised),
                                    )
                                  : Container(color: AppColors.raised),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(show.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active
        ? Theme.of(context).colorScheme.onSurface
        : Theme.of(context).hintColor;
    return Padding(
      padding: EdgeInsets.zero,
      child: TvFocusable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.panel),
        child: SizedBox(
          width: 74,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: active ? Colors.white : AppColors.raised,
                  ),
                  child: Icon(icon, color: active ? Colors.black : color),
                ),
                const SizedBox(height: 6),
                // One line, shrunk if need be: "Watch party" wrapped.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label,
                      maxLines: 1,
                      style: Theme.of(context)
                          .textTheme
                          .labelSmall
                          ?.copyWith(color: color)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RatingSheet extends StatelessWidget {
  const _RatingSheet({this.current});

  final int? current;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Your rating', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                // The backend only accepts whole numbers 1–10.
                for (var value = 1; value <= 10; value++)
                  ChoiceChip(
                    label: Text('$value'),
                    selected: value == current,
                    onSelected: (_) => Navigator.of(context).pop(value),
                  ),
              ],
            ),
            if (current != null) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () => Navigator.of(context).pop(0),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Remove my rating'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EpisodesSliver extends ConsumerWidget {
  const _EpisodesSliver({
    required this.provider,
    required this.saved,
    required this.season,
    required this.onPlay,
    required this.onDownload,
    this.query = '',
    this.compact = false,
  });

  final String query;

  /// A dense grid of numbers instead of cards.
  final bool compact;

  /// The source the episodes are listed from.
  final String provider;

  /// The entry the page was opened on, which progress is looked up by.
  final ShowRef saved;
  final Season season;
  final void Function(Episode episode, int resumeAt) onPlay;
  final void Function(Episode episode) onDownload;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Seasons from `/api/shows/:id` sometimes arrive with their episodes
    // already inlined; only go back to the network when they didn't.
    if (season.episodes.isNotEmpty) {
      return _list(context, ref, season.episodes);
    }

    final episodesAsync = ref.watch(
        seasonEpisodesProvider((provider: provider, seasonId: season.id)));

    return episodesAsync.when(
      loading: () => const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
      error: (error, _) => SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Text('Could not load episodes: ${ErrorState.messageFor(error)}'),
        ),
      ),
      data: (episodes) => _list(context, ref, episodes),
    );
  }

  Widget _list(BuildContext context, WidgetRef ref, List<Episode> all) {
    if (all.isEmpty) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('No episodes listed for this season.'),
        ),
      );
    }

    // The season isn't stamped on every listing, and the filter matches on it.
    for (final e in all) {
      e.season ??= season;
    }
    final episodes = filterEpisodes(all, query);
    if (episodes.isEmpty) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('No episodes match.'),
        ),
      );
    }

    final watched = ref.watch(showProgressProvider(saved)).value;
    final hideSpoilers = ref.watch(appPreferencesProvider).hideSpoilers;

    if (compact) return _grid(context, episodes, watched ?? const {});

    return SliverList.separated(
      itemCount: episodes.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final episode = episodes[i];
        final progress = watched?[episode.id];
        // Anything not yet started or finished can still spoil.
        final hidden = hideSpoilers && progress == null;
        final resumeAt =
            progress?.completed == true ? 0 : (progress?.progressSeconds ?? 0);

        return ListTile(
          onTap: () => onPlay(episode, resumeAt),
          leading: SizedBox(
            width: 64,
            height: 40,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: episode.poster != null && !hidden
                  ? CachedNetworkImage(
                      imageUrl: episode.poster!,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) =>
                          Container(color: AppColors.raised),
                    )
                  : Container(
                      color: AppColors.raised,
                      alignment: Alignment.center,
                      child: Text('${episode.number}'),
                    ),
            ),
          ),
          title: Text(
              '${episode.number}. ${episode.title ?? 'Episode ${episode.number}'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (episode.overview != null && !hidden)
                Text(episode.overview!,
                    maxLines: 2, overflow: TextOverflow.ellipsis),
              if (progress != null && progress.progressFraction != null) ...[
                const SizedBox(height: 6),
                LinearProgressIndicator(
                  value: progress.completed ? 1 : progress.progressFraction,
                  minHeight: 2,
                ),
              ],
            ],
          ),
          trailing: IconButton(
            icon: const Icon(Icons.download_outlined),
            tooltip: 'Download for offline',
            onPressed: () => onDownload(episode),
          ),
        );
      },
    );
  }

  Widget _grid(BuildContext context, List<Episode> episodes,
      Map<String, HistoryEntry> watched) {
    final scheme = Theme.of(context).colorScheme;
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverGrid.builder(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 64,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
        ),
        itemCount: episodes.length,
        itemBuilder: (context, i) {
          final episode = episodes[i];
          final progress = watched[episode.id];
          final done = progress?.completed == true;
          // Long press downloads, which the card layout has a button for.
          return OutlinedButton(
            style: OutlinedButton.styleFrom(
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
              backgroundColor: done
                  ? scheme.primary.withValues(alpha: 0.28)
                  : progress != null
                      ? scheme.primary.withValues(alpha: 0.12)
                      : null,
            ),
            onPressed: () =>
                onPlay(episode, done ? 0 : (progress?.progressSeconds ?? 0)),
            onLongPress: () => onDownload(episode),
            child: Text('${episode.number}'),
          );
        },
      ),
    );
  }
}
