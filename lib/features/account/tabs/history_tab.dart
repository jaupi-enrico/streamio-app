import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/models.dart';
import '../../../core/progress_overlay.dart';
import '../../../shared/widgets/async_states.dart';
import '../../../state/api_providers.dart';
import '../../../state/show_summary_providers.dart';
import '../account_providers.dart';
import '../widgets/action_row.dart';
import '../library_filters.dart';
import '../widgets/filter_bar.dart';
import '../widgets/paging.dart';
import '../../../shared/theme/app_colors.dart';

/// Watch history, with the same per-entry and clear-all deletes the web
/// account page has.
///
/// Pages like the library tabs. It used to ask for `limit: 100` in one shot,
/// which silently truncated anyone with a longer history — the server's own
/// cap is 100 per request, so there was no bigger number to ask for.
class HistoryTab extends ConsumerWidget {
  const HistoryTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(historyProvider);
    final notifier = ref.read(historyProvider.notifier);

    Future<void> refresh() => notifier.refresh();

    Future<void> clearAll() async {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Clear watch history?'),
          content: const Text('This removes every entry. It can\'t be undone.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Clear'),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;

      final ok = await runGuarded(
        context,
        () => ref.read(accountApiProvider).clearHistory(),
        successMessage: 'History cleared',
      );
      if (ok) notifier.clear();
    }

    Future<void> complete(HistoryEntry entry) async {
      final ok = await runGuarded(
        context,
        () => ref.read(accountApiProvider).markComplete(
              provider: entry.provider,
              showId: entry.showId,
              episodeId: entry.episodeId,
            ),
        successMessage: 'Marked as complete',
      );
      if (!ok) return;
      bool same(HistoryEntry e) =>
          e.provider == entry.provider &&
          e.showId == entry.showId &&
          e.episodeId == entry.episodeId;
      if (ref.read(historyFilterProvider).completed == false) {
        notifier.removeWhere(same);
      } else {
        notifier.updateWhere(
          same,
          (e) => HistoryEntry(
            provider: e.provider,
            showId: e.showId,
            episodeId: e.episodeId,
            episodeLabel: e.episodeLabel,
            title: e.title,
            poster: e.poster,
            progressSeconds: e.durationSeconds ?? e.progressSeconds,
            durationSeconds: e.durationSeconds,
            completed: true,
            watchedAt: e.watchedAt,
          ),
        );
      }
    }

    final filter = ref.watch(historyFilterProvider);
    void apply(LibraryFilter next) =>
        ref.read(historyFilterProvider.notifier).set(next);
    String day(DateTime d) => MaterialLocalizations.of(context).formatShortDate(d);
    final bar = LibraryFilterBar(
      filter: filter,
      onChanged: apply,
      extra: [
        FilterDropdown<bool>(
          value: filter.completed,
          any: 'Any status',
          options: const {true: 'Completed', false: 'In progress'},
          onChanged: (v) => apply(filter.withCompleted(v)),
        ),
        TextButton.icon(
          icon: const Icon(Icons.date_range, size: 18),
          label: Text(filter.from == null
              ? 'Any date'
              : '${day(filter.from!)} – ${day(filter.to!)}'),
          onPressed: () async {
            final range = await showDateRangePicker(
              context: context,
              firstDate: DateTime(2000),
              lastDate: DateTime.now(),
              initialDateRange: filter.from == null
                  ? null
                  : DateTimeRange(start: filter.from!, end: filter.to!),
            );
            if (range != null) {
              apply(filter.withDates(range.start, range.end));
            }
          },
        ),
      ],
    );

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
        message: filter.isEmpty
            ? 'Nothing watched yet.'
            : 'Nothing matches these filters.',
        icon: Icons.history,
      ));
    }

    // "Clear history" only once the list has actually ended. Rendered under a
    // half-loaded list it reads as the bottom of the history, which it isn't.
    final hasClear = list.exhausted;

    return RefreshIndicator(
      onRefresh: refresh,
      child: PagedScrollLoader(
        onLoadMore: notifier.loadMore,
        child: ListView.separated(
          padding: const EdgeInsets.only(bottom: 24),
          itemCount: list.items.length + 3 + (hasClear ? 1 : 0),
          separatorBuilder: (_, index) =>
              index <= 1 || index >= list.items.length + 1
                  ? const SizedBox.shrink()
                  : const Divider(height: 1),
          itemBuilder: (context, i) {
            if (i == 0) return bar;
            if (i == 1) {
              return PagedListCount(list: list, noun: 'entry');
            }
            final index = i - 2;

            if (index == list.items.length) {
              return PagedListFooter(list: list, onLoadMore: notifier.loadMore);
            }
            if (index > list.items.length) {
              return Padding(
                padding: const EdgeInsets.all(16),
                child: OutlinedButton.icon(
                  onPressed: clearAll,
                  icon: const Icon(Icons.delete_sweep_outlined),
                  label: const Text('Clear history'),
                ),
              );
            }

            final entry = list.items[index];
            return _HistoryTile(
              entry: entry,
              onComplete: entry.completed ? null : () => complete(entry),
              onRemove: () async {
                final ok = await runGuarded(
                  context,
                  () => ref.read(accountApiProvider).deleteHistoryEntry(
                        entry.provider,
                        entry.showId,
                        episodeId: entry.episodeId,
                      ),
                  successMessage: 'Removed',
                );
                if (ok) {
                  notifier.removeWhere((e) =>
                      e.provider == entry.provider &&
                      e.showId == entry.showId &&
                      e.episodeId == entry.episodeId);
                }
              },
            );
          },
        ),
      ),
    );
  }

  static String _formatTime(int seconds) {
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final rest = seconds % 60;
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:'
          '${rest.toString().padLeft(2, '0')}';
    }
    return '$minutes:${rest.toString().padLeft(2, '0')}';
  }
}

/// A history row carries only `(provider, show_id)`, so its title and poster
/// come from [showSummaryProvider] — see there for why.
class _HistoryTile extends ConsumerWidget {
  const _HistoryTile({
    required this.entry,
    required this.onRemove,
    this.onComplete,
  });

  final HistoryEntry entry;
  final VoidCallback? onComplete;
  final Future<void> Function() onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final display = resolveShowDisplay(
      ref,
      provider: entry.provider,
      showId: entry.showId,
      title: entry.title,
      poster: entry.poster,
    );

    return ActionRow(
      tile: ListTile(
        onTap: () => _resume(context, entry, display.title),
        leading: SizedBox(
          width: 60,
          height: 40,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: display.poster != null
                ? CachedNetworkImage(
                    imageUrl: display.poster!,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) =>
                        Container(color: AppColors.raised),
                  )
                : Container(color: AppColors.raised),
          ),
        ),
        title: Text(display.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              [
                if (entry.episodeLabel != null)
                  displayEpisodeLabel(entry.episodeLabel!),
                if (entry.completed)
                  'Watched'
                else
                  'At ${HistoryTab._formatTime(entry.progressSeconds)}',
              ].join(' · '),
              style: Theme.of(context).textTheme.labelSmall,
            ),
            if (entry.progressFraction != null) ...[
              const SizedBox(height: 4),
              LinearProgressIndicator(
                value: entry.completed ? 1 : entry.progressFraction,
                minHeight: 2,
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (onComplete != null)
          IconButton(
            icon: const Icon(Icons.check),
            tooltip: 'Mark as complete',
            onPressed: onComplete,
          ),
        IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Remove',
          onPressed: onRemove,
        ),
      ],
    );
  }

  void _resume(BuildContext context, HistoryEntry entry, String title) {
    final id = entry.episodeId ?? entry.showId;
    final query = {
      'contentType': entry.episodeId != null ? 'episode' : 'movie',
      'showId': entry.showId,
      'title': title,
      if (entry.episodeLabel != null) 'episodeLabel': entry.episodeLabel!,
      if (!entry.completed) 't': '${entry.progressSeconds}',
    };
    context.push(
        '/watch/${entry.provider}/${Uri.encodeComponent(id)}?${Uri(queryParameters: query).query}');
  }
}
