import 'package:flutter/material.dart';

import '../tv.dart';

/// Draws a television's interface smaller. Android gives a TV about 960×540
/// logical pixels, at which the layouts shared with phones come out oversized
/// and a screen holds little. Lays out on a larger canvas and shrinks it to fit.
class TvScale extends StatelessWidget {
  const TvScale({super.key, required this.child});

  static const factor = 0.8;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!isTv(context)) return child;
    final media = MediaQuery.of(context);
    final size = media.size / factor;
    return FittedBox(
      fit: BoxFit.fill,
      child: SizedBox.fromSize(
        size: size,
        child: MediaQuery(
          data: media.copyWith(
            size: size,
            devicePixelRatio: media.devicePixelRatio * factor,
            padding: media.padding / factor,
            viewPadding: media.viewPadding / factor,
            viewInsets: media.viewInsets / factor,
          ),
          child: child,
        ),
      ),
    );
  }
}
