import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../player/playback.dart';
import '../session.dart';

class _Run extends Intent {
  final VoidCallback run;
  const _Run(this.run);
}

/// Disabled while typing, so the key falls through to the text field (Space types a space,
/// Ctrl+Z undoes text) instead of driving the player.
class _RunAction extends Action<_Run> {
  @override
  bool isEnabled(_Run intent) =>
      FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>() == null;

  @override
  Object? invoke(_Run intent) {
    intent.run();
    return null;
  }
}

/// App-wide keys: Space, I, O, ←/→, ↑/↓, Ctrl+Z / Ctrl+Y (PressFrame's style).
class ShortcutsHost extends StatelessWidget {
  final Session session;
  final PlaybackControl playback;
  final Widget child;
  const ShortcutsHost({super.key, required this.session, required this.playback, required this.child});

  @override
  Widget build(BuildContext context) => Shortcuts(
    shortcuts: {
      const SingleActivator(LogicalKeyboardKey.space): _Run(playback.togglePlay),
      const SingleActivator(LogicalKeyboardKey.keyI): _Run(() => session.setTrimStart(playback.position.value)),
      const SingleActivator(LogicalKeyboardKey.keyO): _Run(() => session.setTrimEnd(playback.position.value)),
      const SingleActivator(LogicalKeyboardKey.arrowLeft): _Run(() => playback.stepFrame(-1)),
      const SingleActivator(LogicalKeyboardKey.arrowRight): _Run(() => playback.stepFrame(1)),
      const SingleActivator(LogicalKeyboardKey.arrowUp): _Run(session.previous),
      const SingleActivator(LogicalKeyboardKey.arrowDown): _Run(session.next),
      const SingleActivator(LogicalKeyboardKey.keyZ, control: true): _Run(session.undo),
      const SingleActivator(LogicalKeyboardKey.keyY, control: true): _Run(session.redo),
    },
    child: Actions(
      actions: {_Run: _RunAction()},
      // A scope of our own, so focus that leaves a text field lands back inside these shortcuts.
      child: FocusScope(autofocus: true, child: child),
    ),
  );
}
