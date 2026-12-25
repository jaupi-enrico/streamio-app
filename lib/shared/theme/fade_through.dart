import 'package:flutter/material.dart';

import 'app_colors.dart';

/// The app's one page change: the ground closes over the old screen, then the
/// new one appears on it and settles. Two screens of text never overlap.
Widget fadeThrough(
    BuildContext context, Animation<double> animation, Widget child) {
  if (MediaQuery.disableAnimationsOf(context)) return child;
  final cover = animation.drive(CurveTween(curve: const Interval(0, 0.35)));
  final enter = animation.drive(
      CurveTween(curve: const Interval(0.35, 1, curve: Curves.easeOutCubic)));
  return FadeTransition(
    opacity: cover,
    child: ColoredBox(
      color: AppColors.ground,
      child: FadeTransition(
        opacity: enter,
        child: ScaleTransition(
          scale: enter.drive(Tween(begin: 0.97, end: 1)),
          child: child,
        ),
      ),
    ),
  );
}

class FadeThroughTransitionsBuilder extends PageTransitionsBuilder {
  const FadeThroughTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
          PageRoute<T> route,
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
          Widget child) =>
      fadeThrough(context, animation, child);
}
