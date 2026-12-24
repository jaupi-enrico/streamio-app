import 'package:flutter/material.dart';

import '../../core/models/models.dart';
import '../../core/progress_overlay.dart';

/// Matches an episode number, an "S1E2" label, or words from the title.
List<Episode> filterEpisodes(List<Episode> episodes, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return episodes;
  final number = int.tryParse(q);
  return [
    for (final e in episodes)
      if (number != null
          ? e.number == number
          : '${episodeCode(e.season?.number, e.number)} ${e.title ?? ''}'
              .toLowerCase()
              .contains(q))
        e,
  ];
}

class EpisodeSearchField extends StatelessWidget {
  const EpisodeSearchField({super.key, required this.onChanged});

  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      onChanged: onChanged,
      decoration: const InputDecoration(
        hintText: 'Episode number or title',
        prefixIcon: Icon(Icons.search),
        isDense: true,
        border: OutlineInputBorder(),
      ),
    );
  }
}
