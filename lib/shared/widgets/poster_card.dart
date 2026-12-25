import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/models/models.dart';
import 'tv_focusable.dart';
import '../theme/app_colors.dart';

class PosterCard extends StatelessWidget {
  const PosterCard({
    super.key,
    required this.show,
    required this.onTap,
    this.width = 140,
  });

  final Show show;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final placeholder = _PosterPlaceholder(title: show.title);
    return TvFocusable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadii.art + 3),
      child: Semantics(
        label: show.title,
        button: true,
        child: SizedBox(
          width: width,
          child: AspectRatio(
            aspectRatio: 2 / 3,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.art),
              child: show.poster != null
                  ? CachedNetworkImage(
                      imageUrl: show.poster!,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => placeholder,
                      errorWidget: (_, __, ___) => placeholder,
                    )
                  : placeholder,
            ),
          ),
        ),
      ),
    );
  }
}

/// Without artwork the card has to say what it is.
class _PosterPlaceholder extends StatelessWidget {
  const _PosterPlaceholder({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.raised,
      padding: const EdgeInsets.all(10),
      alignment: Alignment.bottomLeft,
      child: Text(
        title,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelLarge,
      ),
    );
  }
}
