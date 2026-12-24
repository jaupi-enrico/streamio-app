import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/progress_overlay.dart';
import '../../shared/widgets/async_states.dart';
import '../details/details_providers.dart';
import '../details/episode_filter.dart';

/// The show's episodes, searchable, from inside the player. Pops the one
/// picked.
class EpisodeSheet extends ConsumerStatefulWidget {
  const EpisodeSheet({super.key, required this.show, required this.currentId});

  final ({String provider, String showId}) show;
  final String currentId;

  @override
  ConsumerState<EpisodeSheet> createState() => _EpisodeSheetState();
}

class _EpisodeSheetState extends ConsumerState<EpisodeSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final episodes = ref.watch(flatEpisodesProvider(widget.show));
    final progress = ref.watch(showProgressProvider(widget.show)).value ?? {};

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: EpisodeSearchField(
                  onChanged: (v) => setState(() => _query = v)),
            ),
            Expanded(
              child: episodes.when(
                loading: () => const LoadingState(),
                error: (error, _) => ErrorState(error: error),
                data: (all) {
                  final shown = filterEpisodes(all, _query);
                  if (shown.isEmpty) {
                    return const Center(child: Text('No episodes match.'));
                  }
                  return ListView.builder(
                    itemCount: shown.length,
                    itemBuilder: (context, i) {
                      final e = shown[i];
                      final current = e.id == widget.currentId;
                      return ListTile(
                        autofocus: current,
                        selected: current,
                        title: Text([
                          episodeCode(e.season?.number, e.number),
                          if (e.title != null) e.title!,
                        ].join(' · ')),
                        trailing: progress[e.id]?.completed == true
                            ? const Icon(Icons.check, size: 18)
                            : null,
                        onTap: () => Navigator.of(context).pop(e),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
