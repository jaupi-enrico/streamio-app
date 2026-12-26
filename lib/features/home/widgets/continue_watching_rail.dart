import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/models.dart';
import '../../../core/progress_overlay.dart';
import '../../../shared/widgets/tv_focusable.dart';
import '../../../state/core_providers.dart';
import '../../../state/show_summary_providers.dart';
import '../../../shared/theme/app_colors.dart';

/// `home.js`'s `#continueRow`: landscape cards with a progress bar, tapping
/// straight into playback at the stored position.
class ContinueWatchingRail extends StatelessWidget {
  const ContinueWatchingRail({
    super.key,
    required this.entries,
    required this.onResume,
    this.onDismiss,
  });

  final List<HistoryEntry> entries;

  /// The resolved title is passed along so the watch screen can show it
  /// while it loads — the history row itself has only the show id.
  final void Function(HistoryEntry entry, String title) onResume;
  final void Function(HistoryEntry entry)? onDismiss;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text('Continue watching',
                style: Theme.of(context).textTheme.headlineSmall),
          ),
                    SizedBox(
            height: 176,
            child: FocusTraversalGroup(
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                itemCount: entries.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, i) => _ContinueCard(
                  entry: entries[i],
                  onResume: onResume,
                  onDismiss:
                      onDismiss == null ? null : () => onDismiss!(entries[i]),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SourceBadge extends ConsumerWidget {
  const _SourceBadge({required this.provider});

  final String provider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final label = ref.watch(providerLabelProvider(provider));
    if (label.isEmpty) return const SizedBox.shrink();

    return Align(
      alignment: Alignment.topLeft,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.62),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context)
                .textTheme
                .labelSmall
                ?.copyWith(color: Colors.white),
          ),
        ),
      ),
    );
  }
}

class _ContinueCard extends ConsumerWidget {
  const _ContinueCard(
      {required this.entry, required this.onResume, this.onDismiss});

  final HistoryEntry entry;
  final void Function(HistoryEntry entry, String title) onResume;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final progress = entry.progressFraction;
    // `watch_history` stores only `(provider, show_id)`; the title and poster
    // are hydrated per row — see [showSummaryProvider].
    final display = resolveShowDisplay(
      ref,
      provider: entry.provider,
      showId: entry.showId,
      title: entry.title,
      poster: entry.poster,
    );

    return SizedBox(
      width: 270,
      child: TvFocusable(
        onTap: () => onResume(entry, display.title),
        onLongPress: onDismiss,
        borderRadius: BorderRadius.circular(AppRadii.art + 3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.art),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (display.poster != null)
                      CachedNetworkImage(
                          imageUrl: display.poster!, fit: BoxFit.cover)
                    else
                      Container(color: AppColors.raised),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Colors.black],
                          stops: [0.25, 1],
                        ),
                      ),
                    ),
                    // The rail spans every source, not just the one being
                    // browsed, so each card says where it came from.
                    Positioned(
                      top: 8,
                      left: 8,
                      right: 8,
                      child: _SourceBadge(provider: entry.provider),
                    ),
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 10,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            display.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          if (entry.episodeLabel != null)
                            Text(
                              displayEpisodeLabel(entry.episodeLabel!),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall
                                  ?.copyWith(color: theme.hintColor),
                            ),
                          if (progress != null) ...[
                            const SizedBox(height: 8),
                            LinearProgressIndicator(
                              value: progress,
                              minHeight: 4,
                              borderRadius: BorderRadius.circular(2),
                              backgroundColor: Colors.white24,
                              valueColor: AlwaysStoppedAnimation(
                                  theme.colorScheme.primary),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
