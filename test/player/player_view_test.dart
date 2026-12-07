import 'package:cutframe/models/light_params.dart';
import 'package:cutframe/player/player_view.dart';
import 'package:cutframe/session.dart';
import 'package:cutframe/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes.dart';

void main() {
  late Session session;
  late FakePlayback playback;

  Future<void> pump(WidgetTester tester) async {
    session = Session()..addClips([clipFor(r'C:\v\a.mp4'), clipFor(r'C:\v\b.mp4')]);
    playback = FakePlayback();
    await tester.pumpWidget(
      MaterialApp(
        theme: cutFrameTheme,
        home: Scaffold(body: PlayerView(session: session, playback: playback)),
      ),
    );
  }

  IconButton button(WidgetTester tester, String tooltip) => tester.widget<IconButton>(
    find.ancestor(of: find.byTooltip(tooltip), matching: find.byType(IconButton)),
  );

  testWidgets('opens the selected clip and the next one on selection', (tester) async {
    await pump(tester);
    expect(playback.calls, contains(r'open C:\v\a.mp4'));
    session.select(1);
    await tester.pump();
    expect(playback.calls.last, r'open C:\v\b.mp4');
  });

  testWidgets('a drag pushes the live light once per distinct value', (tester) async {
    await pump(tester);
    playback.calls.clear();
    const p = LightParams(brightness: 0.5);
    session.dragLight(p);
    await tester.pump();
    session.dragLight(p);
    await tester.pump();
    expect(playback.calls, ['setLight ${p.toJson()}']);
    session.commitLight(p); // live null, clip light == p: nothing new to send, no flash of null
    await tester.pump();
    expect(playback.calls, hasLength(1));
  });

  testWidgets('holding Before clears the light, letting go restores it', (tester) async {
    await pump(tester);
    const p = LightParams(contrast: 0.3);
    session.commitLight(p);
    await tester.pump();
    playback.calls.clear();

    final hold = await tester.startGesture(tester.getCenter(find.text('Before / After')));
    await tester.pump();
    expect(session.showBefore.value, isTrue);
    expect(playback.calls, ['setLight null']);

    await hold.up();
    await tester.pump();
    expect(session.showBefore.value, isFalse);
    expect(playback.calls.last, 'setLight ${p.toJson()}');
  });

  testWidgets('undo is disabled until there is something to undo', (tester) async {
    await pump(tester);
    expect(button(tester, 'Undo (Ctrl+Z)').onPressed, isNull);
    session.commitLight(const LightParams(brightness: 0.2));
    await tester.pump();
    expect(button(tester, 'Undo (Ctrl+Z)').onPressed, isNotNull);
  });

  testWidgets('remove takes the selected clip out of the batch', (tester) async {
    await pump(tester);
    session.select(1);
    await tester.pump();
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pump();
    expect(session.clips.map((c) => c.path), [r'C:\v\a.mp4']);
    expect(playback.calls.last, r'open C:\v\a.mp4');
  });

  testWidgets('play and frame buttons reach the player', (tester) async {
    await pump(tester);
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();
    expect(find.byIcon(Icons.pause), findsOneWidget);
    await tester.tap(find.byIcon(Icons.skip_next));
    await tester.tap(find.byIcon(Icons.skip_previous));
    expect(playback.calls.sublist(playback.calls.length - 3), ['togglePlay', 'stepFrame 1', 'stepFrame -1']);
    playback.position.value = const Duration(milliseconds: 83500);
    await tester.pump();
    expect(find.text('1:23.500 / 0:10.000'), findsOneWidget);
  });
}
