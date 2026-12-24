import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/local_media.dart';

/// The frame under the thumb while scrubbing, cut out of a sprite sheet.
class SeekPreview extends StatelessWidget {
  const SeekPreview({
    super.key,
    required this.cues,
    required this.position,
    required this.duration,
  });

  final List<ThumbCue> cues;
  final Duration position;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final cue = thumbAt(cues, position);
    if (cue == null) return const SizedBox.shrink();
    final fraction = duration > Duration.zero
        ? position.inMilliseconds / duration.inMilliseconds
        : 0.0;

    return Align(
      alignment: Alignment((fraction.clamp(0, 1) * 2 - 1).toDouble(), 0),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          width: cue.width.toDouble(),
          height: cue.height.toDouble(),
          child: Stack(
            children: [
              Positioned(
                left: -cue.x.toDouble(),
                top: -cue.y.toDouble(),
                child: CachedNetworkImage(imageUrl: cue.url),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
