import 'dart:async';

import 'package:cutframe/engine/apply_job.dart';
import 'package:cutframe/models/light_params.dart';
import 'package:cutframe/session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_services.dart';

/// a.mp4 trimmed, b.mp4 light edited, c.mp4 untouched.
Session batch() {
  final session = Session()..addClips([ready(r'D:\v\a.mp4'), ready(r'D:\v\b.mp4'), ready(r'D:\v\c.mp4')]);
  session.setTrimEnd(s(5));
  session.select(1);
  session.commitLight(const LightParams(brightness: 0.3));
  session.select(0);
  return session;
}

Future<void> openConfirm(WidgetTester tester) async {
  await tester.tap(find.text('3 Apply'));
  await tester.pumpAndSettle();
}

Future<void> confirm(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the confirm dialog names the count and the Recycle Bin', (tester) async {
    await pumpShell(tester, batch(), FakeServices());
    await openConfirm(tester);
    expect(find.text('Apply edits to 2 clips?'), findsOneWidget);
    expect(find.textContaining('Recycle Bin'), findsOneWidget);
  });

  testWidgets('Cancel in the dialog runs nothing', (tester) async {
    final fake = FakeServices();
    final session = batch();
    await pumpShell(tester, session, fake);
    await openConfirm(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(fake.queues, isEmpty);
    expect(session.clips.where((c) => c.isEdited).length, 2);
  });

  testWidgets('progress rows update, then the summary counts and failure messages show', (tester) async {
    final gate = Completer<void>();
    final fake = FakeServices()
      ..makeQueue = () => FakeQueue()
        ..gate = gate
        ..outcomes[r'D:\v\b.mp4'] = const ApplyResult(
          r'D:\v\b.mp4',
          ApplyOutcome.failed,
          'The file is open in another app. Close it and try again.',
        );
    await pumpShell(tester, batch(), fake);
    await openConfirm(tester);
    await confirm(tester);
    expect(fake.queues.single.ran!.length, 3, reason: 'untouched clips go to the queue, which skips them');
    expect(find.text('Working… 50%'), findsNWidgets(2));
    expect(find.text('c.mp4'), findsNothing, reason: 'rows only for edited clips');

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Edited 1 · Skipped 1 · Failed 1'), findsOneWidget);
    expect(find.text('The file is open in another app. Close it and try again.'), findsOneWidget); // on its row
    expect(find.text('Done'), findsWidgets);
  });

  testWidgets('only edited clips are re-read and get their keyframes reloaded', (tester) async {
    final fake = FakeServices()
      ..makeQueue = () => FakeQueue()
        ..outcomes[r'D:\v\b.mp4'] = const ApplyResult(r'D:\v\b.mp4', ApplyOutcome.failed, 'The edit failed. The original is unchanged.');
    final session = batch();
    await pumpShell(tester, session, fake);
    await openConfirm(tester);
    await confirm(tester);
    expect(fake.probeCalls, [r'D:\v\a.mp4']);
    expect(fake.keyframeCalls, [r'D:\v\a.mp4']);
    final a = session.clips[0], b = session.clips[1];
    expect(a.isEdited, isFalse, reason: 'markApplied resets the edit');
    expect(a.info.duration, s(5), reason: 'new file info from the probe');
    expect(a.keyframes, isNotNull, reason: 'keyframes reloaded');
    expect(b.isLightEdited, isTrue, reason: 'a failed clip keeps its edit');
  });

  testWidgets('Cancel while running asks the queue to stop', (tester) async {
    final gate = Completer<void>();
    final fake = FakeServices()..makeQueue = () => FakeQueue()..gate = gate;
    await pumpShell(tester, batch(), fake);
    await openConfirm(tester);
    await confirm(tester);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
    await tester.pump();
    expect(fake.queues.single.cancelled, isTrue);
    expect(find.text('Stopping after the current clips…'), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('Done goes back to Edit', (tester) async {
    await pumpShell(tester, batch(), FakeServices());
    await openConfirm(tester);
    await confirm(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    expect(find.text('Set start here'), findsOneWidget);
  });
}
