import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamio/features/account/widgets/action_row.dart';

/// A button inside a focused [ListTile] can't be reached with a D-pad, which
/// no touch test notices.
void main() {
  testWidgets('right walks from a row to its buttons and back', (tester) async {
    final pressed = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(children: [
          ActionRow(
            tile: ListTile(
                autofocus: true,
                title: const Text('row'),
                onTap: () => pressed.add('row')),
            actions: [
              IconButton(
                  icon: const Icon(Icons.check),
                  onPressed: () => pressed.add('check')),
              IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => pressed.add('close')),
            ],
          ),
        ]),
      ),
    ));
    await tester.pumpAndSettle();

    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    for (final key in [
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.enter,
    ]) {
      await press(key);
    }
    expect(pressed, ['check', 'close', 'row']);
  });
}
