import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android's picture-in-picture, over the `streamio/pip` channel answered by
/// `MainActivity.kt`. No other platform has it here: iOS can only float an
/// AVPlayer, and the desktop embedders offer nothing.
class PictureInPicture {
  PictureInPicture._();

  static const _channel = MethodChannel('streamio/pip');

  /// True while the app is shrunk into the floating window.
  static final active = ValueNotifier<bool>(false);

  /// Called when the window is dismissed rather than expanded, so whatever is
  /// playing can stop: the engine would otherwise carry on unseen.
  static VoidCallback? onClosed;

  static Future<bool> isSupported() async {
    if (!Platform.isAndroid) return false;
    _channel.setMethodCallHandler(_handle);
    try {
      return await _channel.invokeMethod<bool>('isSupported') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> enter() => _channel.invokeMethod<void>('enter');

  static Future<void> _handle(MethodCall call) async {
    if (call.method != 'changed') return;
    final args = (call.arguments as Map).cast<String, Object?>();
    active.value = args['active'] == true;
    if (args['closed'] == true) onClosed?.call();
  }
}
