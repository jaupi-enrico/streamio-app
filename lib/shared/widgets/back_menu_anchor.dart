import 'package:flutter/material.dart';

/// A [MenuAnchor] that Back closes. The plain one ignores Android's Back, so
/// pressing it with a menu open left the screen, or the app, instead.
class BackMenuAnchor extends StatefulWidget {
  const BackMenuAnchor({
    super.key,
    required this.menuChildren,
    required this.builder,
    this.style,
  });

  final List<Widget> menuChildren;
  final MenuAnchorChildBuilder builder;
  final MenuStyle? style;

  @override
  State<BackMenuAnchor> createState() => _BackMenuAnchorState();
}

class _BackMenuAnchorState extends State<BackMenuAnchor> {
  final _menu = MenuController();
  bool _open = false;

  void _setOpen(bool open) {
    if (mounted) setState(() => _open = open);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_open,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _menu.close();
      },
      child: MenuAnchor(
        controller: _menu,
        style: widget.style,
        menuChildren: widget.menuChildren,
        onOpen: () => _setOpen(true),
        onClose: () => _setOpen(false),
        builder: widget.builder,
      ),
    );
  }
}
