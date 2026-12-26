import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/models.dart';
import '../../../shared/widgets/async_states.dart';
import '../../../state/api_providers.dart';
import '../../../state/core_providers.dart';
import '../../../state/show_summary_providers.dart';
import '../account_providers.dart';
import '../widgets/action_row.dart';
import '../library_filters.dart';
import '../widgets/filter_bar.dart';
import '../widgets/paging.dart';
import '../../../shared/theme/app_colors.dart';

enum LibraryKind { watchlist, favorites }

/// The watchlist and favorites tabs — same shape, different endpoint, so one
/// widget covers both. Both page: the server sends 24 rows at a time and the
/// list grows on scroll or on **Load more**.
class LibraryTab extends ConsumerWidget {
  const LibraryTab({super.key, required this.kind});

  final LibraryKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider =
        kind == LibraryKind.watchlist ? watchlistProvider : favoritesProvider;
    final list = ref.watch(provider);
    final notifier = ref.read(provider.notifier);

    Future<void> refresh() => notifier.refresh();

    Future<void> remove(LibraryEntry entry) async {
      final api = ref.read(accountApiProvider);
      final ok = await runGuarded(
        context,
        () => kind == LibraryKind.watchlist
            ? api.removeFromWatchlist(entry.provider, entry.showId)
            : api.removeFavorite(entry.provider, entry.showId),
        successMessage: 'Removed',
      );
      // Drop the row in place rather than reloading — a refresh would throw
      // away every page the user has scrolled through to get here.
      if (ok) {
        notifier.removeWhere((e) =>
            e.provider == entry.provider && e.showId == entry.showId);
      }
    }

    final filterProvider = kind == LibraryKind.watchlist
        ? watchlistFilterProvider
        : favoritesFilterProvider;
    final filter = ref.watch(filterProvider);
    final bar = LibraryFilterBar(
      filter: filter,
      onChanged: (next) => ref.read(filterProvider.notifier).set(next),
      extra: [
        FilterDropdown<int>(
          value: filter.minRating,
          any: 'Any rating',
          // Your own score on favorites; the title's on the watchlist.
          options: const {9: '9+', 8: '8+', 7: '7+', 6: '6+'},
          onChanged: (v) => ref
              .read(filterProvider.notifier)
              .set(filter.withMinRating(v)),
        ),
      ],
    );
    // Nothing stores a title's score server-side, so the watchlist tests it on
    // each row once its details are in.
    final rowRating =
        kind == LibraryKind.watchlist ? filter.minRating : null;

    // The bar stays put whatever the listing is doing, so a filter that
    // matches nothing can still be changed.
    Widget withBar(Widget body) => RefreshIndicator(
          onRefresh: refresh,
          child: ListView(children: [
            bar,
            SizedBox(
                height: MediaQuery.sizeOf(context).height * 0.45, child: body),
          ]),
        );

    if (list.loading) return withBar(const LoadingState());
    if (list.error != null && list.items.isEmpty) {
      return withBar(ErrorState(error: list.error!, onRetry: refresh));
    }

    if (list.items.isEmpty) {
      return withBar(EmptyState(
        message: !filter.isEmpty
            ? 'Nothing matches these filters.'
            : kind == LibraryKind.watchlist
                ? 'Your watchlist is empty. Add titles from their page.'
                : 'No favorites yet.',
        icon: kind == LibraryKind.watchlist
            ? Icons.bookmark_border
            : Icons.favorite_border,
      ));
    }

    return RefreshIndicator(
      onRefresh: refresh,
      child: PagedScrollLoader(
        onLoadMore: notifier.loadMore,
        child: ListView.builder(
          padding: const EdgeInsets.only(bottom: 8),
          // The bar, the count, the rows, then the footer — which stays in the
          // list even once exhausted, so it can hand focus on instead of
          // vanishing out from under a remote.
          itemCount: list.items.length + 3,
          itemBuilder: (context, i) {
            if (i == 0) return bar;
            if (i == 1) {
              return rowRating != null
                  ? const SizedBox.shrink()
                  : PagedListCount(
                      list: list,
                      noun: kind == LibraryKind.watchlist
                          ? 'title'
                          : 'favorite',
                    );
            }
            final index = i - 2;
            if (index == list.items.length) {
              return PagedListFooter(list: list, onLoadMore: notifier.loadMore);
            }
            final entry = list.items[index];
            return _LibraryTile(
              key: ValueKey('${entry.provider}:${entry.showId}'),
              entry: entry,
              minRating: rowRating,
              onRemove: () => remove(entry),
            );
          },
        ),
      ),
    );
  }
}

/// The row only stores `(provider, show_id)`, so the title and poster are
/// looked up through [showSummaryProvider] — see there for why.
class _LibraryTile extends ConsumerWidget {
  const _LibraryTile({
    super.key,
    required this.entry,
    required this.onRemove,
    this.minRating,
  });

  final LibraryEntry entry;

  /// Hides the row unless the title's own score reaches this.
  final int? minRating;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final display = resolveShowDisplay(
      ref,
      provider: entry.provider,
      showId: entry.showId,
      title: entry.title,
      poster: entry.poster,
    );

    final min = minRating;
    if (min != null) {
      final show = ref
          .watch(showSummaryProvider(ShowRef(entry.provider, entry.showId)))
          .value;
      final rating = switch (show) {
        TvShow(:final rating) => rating,
        Movie(:final rating) => rating,
        _ => null,
      };
      if (rating == null || rating < min) return const SizedBox.shrink();
    }

    final sourceName = ref
            .watch(providerCatalogProvider)
            .value
            ?.byName(entry.provider)
            ?.displayName ??
        entry.provider;

    return ActionRow(
      tile: ListTile(
        onTap: () => context.push(
            '/details/${entry.provider}/${Uri.encodeComponent(entry.showId)}'),
        leading: SizedBox(
          width: 44,
          height: 64,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: display.poster != null
                ? CachedNetworkImage(
                    imageUrl: display.poster!,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) =>
                        Container(color: AppColors.raised),
                  )
                : Container(
                    color: AppColors.raised,
                    child: const Icon(Icons.movie_outlined,
                        color: Colors.white24, size: 18),
                  ),
          ),
        ),
        title: Text(display.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(sourceName,
            style: Theme.of(context).textTheme.labelSmall),
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Remove',
          onPressed: onRemove,
        ),
      ],
    );
  }
}
