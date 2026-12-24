/// The player's keyboard shortcuts, as the web's `logic/shortcuts.ts` binds
/// them. One table drives both the key handling and the help dialog.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum PlayerCommand {
  playPause,
  nextEpisode,
  previousEpisode,
  skipSegment,
  seekBack,
  seekForward,
  back10,
  forward10,
  back30,
  forward30,
  jump,
  volumeUp,
  volumeDown,
  mute,
  cycleSubtitles,
  faster,
  slower,
  normalSpeed,
  fullscreen,
  pictureInPicture,
  stats,
  help,
  exit,
}

class PlayerIntent extends Intent {
  const PlayerIntent(this.command,
      {this.tenths = 0, this.arrow = false, this.always = false});

  final PlayerCommand command;

  /// Where [PlayerCommand.jump] goes, in tenths of the duration.
  final int tenths;

  /// Bound to an arrow key, which a D-pad needs for moving focus.
  final bool arrow;

  /// Works with single-key shortcuts turned off.
  final bool always;
}

const _seeking = {
  PlayerCommand.seekBack,
  PlayerCommand.seekForward,
  PlayerCommand.back10,
  PlayerCommand.forward10,
  PlayerCommand.back30,
  PlayerCommand.forward30,
  PlayerCommand.jump,
};

/// Whether [command] moves the playhead, which `controls_on_seek` can keep
/// from raising the overlay.
bool isSeekCommand(PlayerCommand command) => _seeking.contains(command);

/// [tv] leaves the vertical arrows alone: a remote moves focus with them, and
/// its volume keys belong to the system.
Map<ShortcutActivator, PlayerIntent> playerShortcuts({required bool tv}) {
  PlayerIntent i(PlayerCommand c) => PlayerIntent(c);
  const digits = [
    (LogicalKeyboardKey.digit0, LogicalKeyboardKey.numpad0),
    (LogicalKeyboardKey.digit1, LogicalKeyboardKey.numpad1),
    (LogicalKeyboardKey.digit2, LogicalKeyboardKey.numpad2),
    (LogicalKeyboardKey.digit3, LogicalKeyboardKey.numpad3),
    (LogicalKeyboardKey.digit4, LogicalKeyboardKey.numpad4),
    (LogicalKeyboardKey.digit5, LogicalKeyboardKey.numpad5),
    (LogicalKeyboardKey.digit6, LogicalKeyboardKey.numpad6),
    (LogicalKeyboardKey.digit7, LogicalKeyboardKey.numpad7),
    (LogicalKeyboardKey.digit8, LogicalKeyboardKey.numpad8),
    (LogicalKeyboardKey.digit9, LogicalKeyboardKey.numpad9),
  ];

  return {
    for (final key in [
      LogicalKeyboardKey.mediaPlayPause,
      LogicalKeyboardKey.mediaPlay,
      LogicalKeyboardKey.mediaPause,
    ])
      SingleActivator(key):
          const PlayerIntent(PlayerCommand.playPause, always: true),
    const SingleActivator(LogicalKeyboardKey.mediaRewind):
        const PlayerIntent(PlayerCommand.back10, always: true),
    const SingleActivator(LogicalKeyboardKey.mediaFastForward):
        const PlayerIntent(PlayerCommand.forward10, always: true),
    const SingleActivator(LogicalKeyboardKey.escape):
        const PlayerIntent(PlayerCommand.exit, always: true),
    const CharacterActivator('?'):
        const PlayerIntent(PlayerCommand.help, always: true),
    const SingleActivator(LogicalKeyboardKey.space): i(PlayerCommand.playPause),
    const SingleActivator(LogicalKeyboardKey.keyK): i(PlayerCommand.playPause),
    const SingleActivator(LogicalKeyboardKey.keyN):
        i(PlayerCommand.nextEpisode),
    const SingleActivator(LogicalKeyboardKey.keyP):
        i(PlayerCommand.previousEpisode),
    const SingleActivator(LogicalKeyboardKey.keyS):
        i(PlayerCommand.skipSegment),
    const SingleActivator(LogicalKeyboardKey.arrowLeft):
        const PlayerIntent(PlayerCommand.seekBack, arrow: true),
    const SingleActivator(LogicalKeyboardKey.arrowRight):
        const PlayerIntent(PlayerCommand.seekForward, arrow: true),
    const SingleActivator(LogicalKeyboardKey.arrowLeft, shift: true):
        i(PlayerCommand.back30),
    const SingleActivator(LogicalKeyboardKey.arrowRight, shift: true):
        i(PlayerCommand.forward30),
    const SingleActivator(LogicalKeyboardKey.keyJ): i(PlayerCommand.back10),
    const SingleActivator(LogicalKeyboardKey.keyL): i(PlayerCommand.forward10),
    const SingleActivator(LogicalKeyboardKey.home):
        const PlayerIntent(PlayerCommand.jump),
    const SingleActivator(LogicalKeyboardKey.end):
        const PlayerIntent(PlayerCommand.jump, tenths: 10),
    for (var n = 0; n < digits.length; n++) ...{
      SingleActivator(digits[n].$1): PlayerIntent(PlayerCommand.jump, tenths: n),
      SingleActivator(digits[n].$2): PlayerIntent(PlayerCommand.jump, tenths: n),
    },
    if (!tv) ...{
      const SingleActivator(LogicalKeyboardKey.arrowUp):
          i(PlayerCommand.volumeUp),
      const SingleActivator(LogicalKeyboardKey.arrowDown):
          i(PlayerCommand.volumeDown),
    },
    const SingleActivator(LogicalKeyboardKey.keyM): i(PlayerCommand.mute),
    const SingleActivator(LogicalKeyboardKey.keyC):
        i(PlayerCommand.cycleSubtitles),
    const CharacterActivator('>'): i(PlayerCommand.faster),
    const CharacterActivator('<'): i(PlayerCommand.slower),
    const SingleActivator(LogicalKeyboardKey.keyR):
        i(PlayerCommand.normalSpeed),
    const SingleActivator(LogicalKeyboardKey.keyF):
        i(PlayerCommand.fullscreen),
    const SingleActivator(LogicalKeyboardKey.keyI):
        i(PlayerCommand.pictureInPicture),
    const SingleActivator(LogicalKeyboardKey.keyD): i(PlayerCommand.stats),
  };
}

Future<void> showShortcutHelp(BuildContext context, {required int seekStep}) {
  final rows = <(String, String)>[
    ('Space, K', 'Play / pause'),
    ('N / P', 'Next / previous episode'),
    ('S', 'Skip intro, recap or credits'),
    ('← / →', 'Back / forward $seekStep seconds'),
    ('J / L', 'Back / forward 10 seconds'),
    ('Shift + ← / →', 'Back / forward 30 seconds'),
    ('Home / End', 'Jump to the start or end'),
    ('0 – 9', 'Jump to 0% – 90%'),
    ('↑ / ↓', 'Volume up / down'),
    ('M', 'Mute'),
    ('C', 'Cycle subtitles'),
    ('> / <', 'Speed up / slow down'),
    ('R', 'Normal speed'),
    ('F', 'Fullscreen'),
    ('I', 'Picture in picture'),
    ('D', 'Playback stats'),
    ('?', 'This list'),
    ('Esc', 'Leave fullscreen or the player'),
  ];
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Keyboard shortcuts'),
      content: SizedBox(
        width: 420,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final (keys, label) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    SizedBox(
                        width: 130,
                        child: Text(keys,
                            style: const TextStyle(
                                fontWeight: FontWeight.w600))),
                    Expanded(child: Text(label)),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close')),
      ],
    ),
  );
}
