import 'package:flutter/material.dart';

/// A list row with its buttons beside it rather than in [ListTile.trailing].
///
/// A remote only moves to what lies past the focused widget's edge, so buttons
/// inside a focused row can't be reached from it.
class ActionRow extends StatelessWidget {
  const ActionRow({super.key, required this.tile, required this.actions});

  final Widget tile;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: tile),
        ...actions,
        const SizedBox(width: 16),
      ],
    );
  }
}
