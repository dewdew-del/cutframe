import 'dart:async';
import 'dart:io';

import 'package:cutframe/models/light_params.dart';
import 'package:cutframe/session.dart';
import 'package:cutframe/ui/filmstrip.dart';
import 'package:cutframe/ui/panels.dart';
import 'package:cutframe/ui/review_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes.dart';
import 'fake_services.dart';

TextButton step(WidgetTester tester, String label) => tester.widget<TextButton>(find.widgetWithText(TextButton, label));

void main() {
  testWidgets('the empty state shows the drop zone', (tester) async {
    await pumpShell(tester, Session(), FakeServices());
    expect(find.byKey(const ValueKey('drop-zone')), findsOneWidget);
    expect(find.text('Drop clips here or Import'), findsOneWidget);
    expect(find.byType(Filmstrip), findsNothing);
    expect(step(tester, '2 Review').onPressed, isNull);
    expect(step(tester, '3 Apply').onPressed, isNull);
  });

  testWidgets('importing 2 clips fills the filmstrip and loads keyframes for both', (tester) async {
    final session = Session();
    final fake = FakeServices()..nextImport = (clips: [clipFor(r'D:\v\a.mp4'), clipFor(r'D:\v\b.mp4')], skipped: []);
    await pumpShell(tester, session, fake, picked: [r'D:\v']);
    await tester.tap(find.text('Import clips'));
    await tester.pumpAndSettle();
    expect(find.byType(FilmstripTile), findsNWidgets(2));
    expect(fake.keyframeCalls, [r'D:\v\a.mp4', r'D:\v\b.mp4']);
    expect(session.clips.every((c) => c.keyframes != null), isTrue);
    expect(find.byKey(const ValueKey('drop-zone')), findsNothing);
  });

  testWidgets('skipped files are listed with their reason', (tester) async {
    final fake = FakeServices()
      ..nextImport = (
        clips: [clipFor(r'D:\v\a.mp4')],
        skipped: [(path: r'D:\v\cover.jpg', reason: 'This is a picture, not a video.')],
      );
    await pumpShell(tester, Session(), fake, picked: [r'D:\v']);
    await tester.tap(find.text('Import clips'));
    await tester.pumpAndSettle();
    expect(find.text('These files were not added'), findsOneWidget);
    expect(find.text('cover.jpg'), findsOneWidget);
    expect(find.text('This is a picture, not a video.'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.byType(FilmstripTile), findsOneWidget);
  });

  testWidgets('the step bar switches views', (tester) async {
    final session = Session()..addClips([ready('a.mp4'), ready('b.mp4')]);
    await pumpShell(tester, session, FakeServices());
    expect(find.byType(EditPanel), findsOneWidget);
    expect(step(tester, '3 Apply').onPressed, isNull, reason: 'nothing edited yet');
    await tester.tap(find.text('2 Review'));
    await tester.pumpAndSettle();
    expect(find.byType(ReviewView), findsOneWidget);
    expect(find.byType(EditPanel), findsNothing);
    await tester.tap(find.text('1 Edit'));
    await tester.pumpAndSettle();
    expect(find.byType(EditPanel), findsOneWidget);
  });

  testWidgets('steps and Import are disabled while Apply runs', (tester) async {
    final session = Session()..addClips([ready('a.mp4'), ready('b.mp4')]);
    session.setTrimEnd(s(5));
    final gate = Completer<void>();
    final fake = FakeServices()..makeQueue = () => FakeQueue()..gate = gate;
    await pumpShell(tester, session, fake);
    await tester.tap(find.text('3 Apply'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
    await tester.pumpAndSettle();
    for (final label in ['1 Edit', '2 Review', '3 Apply']) {
      expect(step(tester, label).onPressed, isNull, reason: label);
    }
    expect(tester.widget<PopupMenuButton<VoidCallback>>(find.byKey(const ValueKey('import-menu'))).enabled, isFalse);
    gate.complete();
    await tester.pumpAndSettle();
    expect(step(tester, '1 Edit').onPressed, isNotNull);
    expect(tester.widget<PopupMenuButton<VoidCallback>>(find.byKey(const ValueKey('import-menu'))).enabled, isTrue);
  });

  testWidgets('F1 opens the shortcut list', (tester) async {
    await pumpShell(tester, Session()..addClips([ready('a.mp4')]), FakeServices());
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.f1);
    await tester.pumpAndSettle();
    expect(find.text('Keyboard shortcuts'), findsOneWidget);
  });

  testWidgets('edit and review fit the minimum window (1100 x 700)', (tester) async {
    final session = Session()..addClips([ready('a.mp4'), ready('usb.mp4', onFixedDrive: false)]);
    session.select(1);
    session.commitLight(const LightParams(brightness: 0.3));
    await pumpShell(tester, session, FakeServices());
    tester.view.physicalSize = const Size(1100, 700);
    await tester.pumpAndSettle();
    await tester.tap(find.text('2 Review'));
    await tester.pumpAndSettle();
    expect(find.text("Can't apply: no Recycle Bin on this drive"), findsOneWidget);
  });

  testWidgets('Next on the last clip opens Review', (tester) async {
    final session = Session()..addClips([ready(r'D:\v\a.mp4'), ready(r'D:\v\b.mp4')]);
    await pumpShell(tester, session, FakeServices());
    session.select(1);
    await tester.pumpAndSettle();
    expect(find.byType(ReviewView), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Next'));
    await tester.pumpAndSettle();
    expect(find.byType(ReviewView), findsOneWidget);
  });

  group('delete button', () {
    Future<(Session, FakeServices)> open(WidgetTester tester) async {
      final session = Session()..addClips([ready(r'D:\v\a.mp4'), ready(r'D:\v\b.mp4')]);
      final fake = FakeServices();
      await pumpShell(tester, session, fake);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();
      expect(find.text('Delete a.mp4?'), findsOneWidget);
      return (session, fake);
    }

    testWidgets('Delete sends the file to the Recycle Bin and drops it from the batch', (tester) async {
      final (session, fake) = await open(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(fake.recycled, [r'D:\v\a.mp4']);
      expect(session.clips.map((c) => c.path), [r'D:\v\b.mp4']);
      expect(find.text('a.mp4 was moved to the Recycle Bin.'), findsOneWidget);
    });

    testWidgets('Cancel changes nothing', (tester) async {
      final (session, fake) = await open(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(fake.recycled, isEmpty);
      expect(session.clips, hasLength(2));
    });

    testWidgets('a failed delete keeps the clip and says why', (tester) async {
      final (session, fake) = await open(tester);
      fake.recycleError = const FileSystemException('locked');
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(session.clips, hasLength(2));
      expect(find.text("Couldn't delete a.mp4. It may be open in another app."), findsOneWidget);
    });
  });
}
