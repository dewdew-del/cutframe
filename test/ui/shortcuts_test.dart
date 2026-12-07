import 'package:cutframe/session.dart';
import 'package:cutframe/ui/panels.dart';
import 'package:cutframe/ui/shortcuts.dart';
import 'package:cutframe/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes.dart';
import 'fake_services.dart';

Future<(Session, FakePlayback)> pumpHost(WidgetTester tester) async {
  laptopWindow(tester);
  final session = Session()..addClips([clipFor('a.mp4'), clipFor('b.mp4')]);
  final playback = FakePlayback();
  await tester.pumpWidget(
    MaterialApp(
      theme: cutFrameTheme,
      home: ShortcutsHost(
        session: session,
        playback: playback,
        child: Scaffold(
          body: Align(
            alignment: Alignment.topRight,
            child: SizedBox(width: 300, height: 800, child: EditPanel(session: session, playback: playback)),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return (session, playback);
}

Future<void> ctrl(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump();
}

final startBox = find.descendant(of: find.byKey(const ValueKey('trim-start')), matching: find.byType(EditableText));

void main() {
  testWidgets('Space toggles play once', (tester) async {
    final (_, playback) = await pumpHost(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(playback.calls.where((c) => c == 'togglePlay').length, 1);
  });

  testWidgets('I and O set start and end at the playhead', (tester) async {
    final (session, playback) = await pumpHost(tester);
    session.setKeyframes('a.mp4', [Duration.zero, s(3)]);
    playback.position.value = s(3.4); // snaps back to the keyframe at 3 s
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    playback.position.value = s(8);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyO);
    expect(session.selected!.trimStart, s(3));
    expect(session.selected!.trimEnd, s(8));
  });

  testWidgets('arrows step frames and change clips', (tester) async {
    final (session, playback) = await pumpHost(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(session.selectedIndex, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    expect(session.selectedIndex, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(playback.calls, containsAllInOrder(['stepFrame -1', 'stepFrame 1']));
  });

  testWidgets('Ctrl+Z undoes and Ctrl+Y redoes', (tester) async {
    final (session, _) = await pumpHost(tester);
    session.setTrimEnd(s(5));
    await ctrl(tester, LogicalKeyboardKey.keyZ);
    expect(session.selected!.trimEnd, isNull);
    await ctrl(tester, LogicalKeyboardKey.keyY);
    expect(session.selected!.trimEnd, s(5));
  });

  testWidgets('Space in the Start time box types a space and does not toggle play', (tester) async {
    final (session, playback) = await pumpHost(tester);
    await tester.tap(startBox);
    await tester.pump();
    // An unhandled key event is what lets the engine deliver the typed character to the field.
    final handled = await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(handled, isFalse);
    expect(playback.calls, isNot(contains('togglePlay')));
    // I / O / arrows / Ctrl+Z are text editing here too.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(session.selected!.trimStart, Duration.zero);
    expect(session.selectedIndex, 0);
    expect(tester.binding.focusManager.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>(), isNotNull);
  });

  testWidgets('after leaving the time box, shortcuts work again', (tester) async {
    final (_, playback) = await pumpHost(tester);
    await tester.tap(startBox);
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(playback.calls, contains('togglePlay'));
  });

  testWidgets('holding backslash shows Before, releasing shows After', (tester) async {
    final (session, _) = await pumpHost(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.backslash);
    expect(session.showBefore.value, isTrue);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.backslash);
    expect(session.showBefore.value, isFalse);
  });

  testWidgets('keys do nothing while Apply runs', (tester) async {
    final (session, playback) = await pumpHost(tester);
    session.busy.value = true;
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(session.selectedIndex, 0);
    expect(playback.calls, isNot(contains('togglePlay')));
  });
}
