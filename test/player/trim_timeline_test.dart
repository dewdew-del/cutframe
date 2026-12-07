import 'package:cutframe/player/trim_timeline.dart';
import 'package:cutframe/session.dart';
import 'package:cutframe/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes.dart';

const _w = 400.0;
const _s = Duration(seconds: 1);

void main() {
  late Session session;
  late FakePlayback playback;

  Future<void> pump(WidgetTester tester, {List<Duration>? keyframes}) async {
    session = Session()..addClips([clipFor(r'C:\v\a.mp4')]);
    if (keyframes != null) session.setKeyframes(r'C:\v\a.mp4', keyframes);
    playback = FakePlayback();
    await tester.pumpWidget(
      MaterialApp(
        theme: cutFrameTheme,
        home: Center(
          child: SizedBox(width: _w, child: TrimTimeline(session: session, playback: playback)),
        ),
      ),
    );
  }

  Offset at(WidgetTester tester, double fraction) =>
      tester.getTopLeft(find.byType(TrimTimeline)) + Offset(_w * fraction, 36);

  Future<void> drag(WidgetTester tester, double from, double to) async {
    final g = await tester.startGesture(at(tester, from));
    await g.moveTo(at(tester, (from + to) / 2));
    await g.moveTo(at(tester, to));
    await g.up();
    await tester.pump();
  }

  testWidgets('dragging the end handle to half the width trims the end to ~5 s', (tester) async {
    await pump(tester);
    await drag(tester, 0.995, 0.5);
    expect(session.selected!.trimEnd!.inMilliseconds, closeTo(5000, 50));
    expect(session.canUndo, isTrue);
    session.undo();
    expect(session.canUndo, isFalse, reason: 'a whole drag is one undo entry');
  });

  testWidgets('dragging the start handle snaps to the keyframe before it', (tester) async {
    await pump(tester, keyframes: [Duration.zero, _s * 2, _s * 4]);
    await drag(tester, 0.005, 0.25);
    expect(session.selected!.trimStart, _s * 2);
  });

  testWidgets('the start handle ignores drags until keyframes are loaded', (tester) async {
    await pump(tester);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await drag(tester, 0.005, 0.25);
    expect(session.selected!.trimStart, Duration.zero);
    expect(session.canUndo, isFalse);
  });

  testWidgets('tapping the strip seeks there', (tester) async {
    await pump(tester);
    await tester.tapAt(at(tester, 0.75));
    expect(playback.calls.last, 'seek 7500');
  });

  testWidgets('dragging the strip away from the handles scrubs', (tester) async {
    await pump(tester);
    await drag(tester, 0.3, 0.6);
    expect(playback.calls.last, 'seek 6000');
    expect(session.selected!.isTrimmed, isFalse);
  });
}
