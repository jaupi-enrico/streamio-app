import 'package:flutter/material.dart';

import '../../core/preferences.dart';

/// The accessibility settings a theme can't express: text scale, reduced
/// motion and the keyboard focus outline.
class AccessibilityScope extends StatelessWidget {
  const AccessibilityScope(
      {super.key, required this.preferences, required this.child});

  final Preferences preferences;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        textScaler: preferences.textScale == 1
            ? media.textScaler
            : _ScaledBy(media.textScaler, preferences.textScale),
        disableAnimations:
            media.disableAnimations || preferences.reduceMotion,
      ),
      child: _FocusOutline(
          enabled: preferences.focusHighlight, child: child),
    );
  }
}

/// The system's own text size, times the app's.
class _ScaledBy extends TextScaler {
  const _ScaledBy(this.system, this.factor);

  final TextScaler system;
  final double factor;

  @override
  double scale(double fontSize) => system.scale(fontSize) * factor;

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => system.textScaleFactor * factor;

  @override
  bool operator ==(Object other) =>
      other is _ScaledBy && other.system == system && other.factor == factor;

  @override
  int get hashCode => Object.hash(system, factor);
}

/// A thick yellow outline drawn over whatever has keyboard focus, so it covers
/// every widget without each one having to style its own focused state.
class _FocusOutline extends StatefulWidget {
  const _FocusOutline({required this.enabled, required this.child});

  final bool enabled;
  final Widget child;

  @override
  State<_FocusOutline> createState() => _FocusOutlineState();
}

class _FocusOutlineState extends State<_FocusOutline> {
  Rect? _rect;
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_focusChanged);
    _follow();
  }

  @override
  void didUpdateWidget(_FocusOutline old) {
    super.didUpdateWidget(old);
    _follow();
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_focusChanged);
    super.dispose();
  }

  void _focusChanged() {
    if (!widget.enabled) return;
    _follow();
    WidgetsBinding.instance.scheduleFrame();
  }

  /// Re-measures after every frame the app draws anyway, so the outline stays
  /// on its widget through scrolling without asking for frames of its own.
  void _follow() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      final rect = widget.enabled ? _measure() : null;
      if (rect != _rect) setState(() => _rect = rect);
      if (widget.enabled) _follow();
    });
  }

  Rect? _measure() {
    if (FocusManager.instance.highlightMode != FocusHighlightMode.traditional) {
      return null;
    }
    final node = FocusManager.instance.primaryFocus;
    // A scope holding focus means no control does.
    if (node == null || node is FocusScopeNode || node.context == null) {
      return null;
    }
    final own = context.findRenderObject();
    final box = node.context!.findRenderObject();
    if (own is! RenderBox || box is! RenderBox || !box.attached) return null;
    final rect = box.localToGlobal(Offset.zero, ancestor: own) & box.size;
    // A screen-sized node is a key listener, not a control.
    final size = own.size;
    if (rect.width >= size.width * 0.95 && rect.height >= size.height * 0.95) {
      return null;
    }
    return rect.inflate(2);
  }

  @override
  Widget build(BuildContext context) {
    final rect = _rect;
    return Stack(
      textDirection: TextDirection.ltr,
      fit: StackFit.expand,
      children: [
        widget.child,
        if (widget.enabled && rect != null)
          Positioned.fromRect(
            rect: rect,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border:
                      Border.all(color: const Color(0xFFFFD400), width: 3),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
