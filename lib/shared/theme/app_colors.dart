import 'package:flutter/material.dart';

/// Near-black screens and white controls, so the artwork is the only colour.
/// [signal] is reserved for focus, progress and selection marks.
abstract final class AppColors {
  static const ground = Color(0xFF111115);
  static const surface = Color(0xFF1C1C22);

  /// Fields, menus, chips, and artwork that hasn't loaded.
  static const raised = Color(0xFF2A2A32);
  static const ink = Color(0xFFFFFFFF);
  static const muted = Color(0xFFA6A6B0);
  static const signal = Color(0xFF4D9FFF);
  static const star = Color(0xFFFFCC4D);
}

abstract final class AppRadii {
  static const art = 12.0;
  static const panel = 18.0;
}
