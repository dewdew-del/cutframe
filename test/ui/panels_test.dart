import 'package:cutframe/models/light_params.dart';
import 'package:cutframe/session.dart';
import 'package:cutframe/ui/panels.dart';
import 'package:cutframe/ui/theme.dart';
import 'package:cutframe/ui/time_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes.dart';
import 'fake_services.dart';

Future<(Session, FakePlayback)> pumpPanel(WidgetTester tester) async {
  laptopWindow(tester);
  final session = Session()..addClips([clipFor(r'D:\v\a.mp4')]);
  final playback = FakePlayback();
  await tester.pumpWidget(
    MaterialApp(
      theme: cutFrameTheme,
      home: Scaffold(
        body: Center(
          child: SizedBox(width: 300, height: 800, child: EditPanel(session: session, playback: playback)),
        ),
      ),
    ),
  );
  return (session, playback);
}

void main() {
  group('time format', () {
    test('formatTime', () {
      expect(formatTime(const Duration(milliseconds: 83500)), '1:23.500');
      expect(formatTime(Duration.zero), '0:00.000');
      expect(formatTime(const Duration(milliseconds: 30000), decimals: 1), '0:30.0');
      expect(formatTime(const Duration(milliseconds: 12440), decimals: 1), '0:12.4');
    });

    test('parseTime', () {
      expect(parseTime('1:23.5'), s(83.5));
      expect(parseTime('83.5'), s(83.5));
      expect(parseTime('0:02.5'), s(2.5));
      expect(parseTime('1:01:00'), s(3660));
      expect(parseTime('abc'), isNull);
      expect(parseTime('-1'), isNull);
      expect(parseTime(''), isNull);
      expect(parseTime('1:x'), isNull);
    });
  });

  testWidgets('typing a start time snaps it to a keyframe and the box shows the snapped time', (tester) async {
    final (session, _) = await pumpPanel(tester);
    session.setKeyframes(r'D:\v\a.mp4', [s(0), s(2), s(4)]);
    await tester.pump();
    final start = find.descendant(of: find.byKey(const ValueKey('trim-start')), matching: find.byType(EditableText));
    await tester.enterText(start, '0:02.5');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(session.selected!.trimStart, s(2));
    expect(find.text('0:02.000'), findsOneWidget);
    expect(find.text('Length 0:08.000'), findsOneWidget);
  });

  testWidgets('invalid input reverts', (tester) async {
    final (session, _) = await pumpPanel(tester);
    final end = find.descendant(of: find.byKey(const ValueKey('trim-end')), matching: find.byType(EditableText));
    await tester.enterText(end, 'abc');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(session.selected!.trimEnd, isNull);
    expect(find.descendant(of: find.byKey(const ValueKey('trim-end')), matching: find.text('0:10.000')), findsOneWidget);
  });

  testWidgets('Set start / end here use the playhead', (tester) async {
    final (session, playback) = await pumpPanel(tester);
    session.setKeyframes(session.selected!.path, [Duration.zero, s(3)]);
    playback.position.value = s(3);
    await tester.tap(find.text('Set start here'));
    playback.position.value = s(7);
    await tester.tap(find.text('Set end here'));
    await tester.pump();
    expect(session.selected!.trimStart, s(3));
    expect(session.selected!.trimEnd, s(7));
    expect(find.text('Length 0:04.000'), findsOneWidget);
  });

  testWidgets('a slider drag makes exactly one undo entry', (tester) async {
    final (session, _) = await pumpPanel(tester);
    await tester.drag(find.byKey(const ValueKey('slider-Brightness')), const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(session.selected!.light.brightness, greaterThan(0));
    expect(session.liveLight.value, isNull);
    session.undo();
    expect(session.selected!.light, LightParams.neutral);
    expect(session.canUndo, isFalse);
  });

  testWidgets('sliders are in order and show ±100 values', (tester) async {
    final (session, _) = await pumpPanel(tester);
    final labels = ['Brightness', 'Contrast', 'Shadows', 'Highlights', 'Whites', 'Blacks'];
    final ys = [for (final l in labels) tester.getTopLeft(find.byKey(ValueKey('slider-$l'))).dy];
    expect([...ys]..sort(), ys);
    session.commitLight(const LightParams(contrast: 0.25, blacks: -0.4));
    await tester.pump();
    expect(find.text('+25'), findsOneWidget);
    expect(find.text('-40'), findsOneWidget);
  });

  testWidgets('double-click resets a slider', (tester) async {
    final (session, _) = await pumpPanel(tester);
    session.commitLight(const LightParams(contrast: 0.5));
    await tester.pump();
    final slider = find.byKey(const ValueKey('slider-Contrast'));
    await tester.tap(slider);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(slider);
    await tester.pumpAndSettle();
    expect(session.selected!.light.contrast, 0);
  });

  testWidgets('file info shows size in MB and HDR only when true', (tester) async {
    await pumpPanel(tester);
    expect(find.text('10.0 MB'), findsOneWidget);
    expect(find.text('1920 × 1080'), findsOneWidget);
    expect(find.text('a.mp4'), findsOneWidget);
    expect(find.text('HDR'), findsNothing);
  });
}
