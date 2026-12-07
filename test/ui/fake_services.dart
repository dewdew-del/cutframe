import 'dart:async';

import 'package:cutframe/engine/apply_job.dart';
import 'package:cutframe/engine/apply_queue.dart';
import 'package:cutframe/engine/import.dart';
import 'package:cutframe/models/clip.dart';
import 'package:cutframe/session.dart';
import 'package:cutframe/ui/app_services.dart';
import 'package:cutframe/ui/shell.dart';
import 'package:cutframe/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes.dart';

Duration s(num v) => Duration(microseconds: (v * 1e6).round());

/// A clip whose keyframes are loaded (no spinner on the timeline, so pumpAndSettle settles).
Clip ready(String path, {bool onFixedDrive = true}) =>
    clipFor(path, onFixedDrive: onFixedDrive).copyWith(keyframes: [s(0), s(2), s(4)]);

/// Test queue: edited clips get one 50 % progress event, then wait for [gate], then
/// finish with [outcomes] (default edited). Untouched clips are skipped.
class FakeQueue implements ApplyQueue {
  final _events = StreamController<ApplyProgress>.broadcast(sync: true);
  final outcomes = <String, ApplyResult>{};
  Completer<void>? gate;
  List<Clip>? ran;
  bool cancelled = false;

  @override
  Stream<ApplyProgress> get progress => _events.stream;

  @override
  Future<List<ApplyResult>> run(List<Clip> clips) async {
    ran = clips;
    for (final c in clips.where((c) => c.isEdited)) {
      _events.add(ApplyProgress(c.path, 0.5));
    }
    await gate?.future;
    final results = [
      for (final c in clips)
        c.isEdited ? outcomes[c.path] ?? ApplyResult(c.path, ApplyOutcome.edited) : ApplyResult(c.path, ApplyOutcome.skipped),
    ];
    for (final r in results) {
      _events.add(ApplyProgress(r.path, 1, r));
    }
    return results;
  }

  @override
  void cancel() => cancelled = true;

  // Other public members ApplyQueue may grow are not used by the screens.
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeServices {
  final playback = FakePlayback();
  final keyframeCalls = <String>[], probeCalls = <String>[];
  final queues = <FakeQueue>[];
  final recycled = <String>[];
  Object? recycleError;
  ImportResult nextImport = (clips: <Clip>[], skipped: <({String path, String reason})>[]);
  FakeQueue Function() makeQueue = FakeQueue.new;

  late final services = AppServices(
    playback: playback,
    importPaths: (_) async => nextImport,
    keyframes: (path) async {
      keyframeCalls.add(path);
      return [s(0), s(2), s(4)];
    },
    probe: (path) async {
      probeCalls.add(path);
      return clipFor(path, length: s(5)).info;
    },
    newQueue: () {
      final q = makeQueue();
      queues.add(q);
      return q;
    },
    recycle: (path) async {
      if (recycleError != null) throw recycleError!;
      recycled.add(path);
    },
  );
}

/// A laptop-size window, like PressFrame's tests.
void laptopWindow(WidgetTester tester) {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The whole shell in a laptop window. [picked] is what Import "chooses".
Future<void> pumpShell(WidgetTester tester, Session session, FakeServices fake, {List<String> picked = const []}) async {
  laptopWindow(tester);
  await tester.pumpWidget(
    MaterialApp(
      theme: cutFrameTheme,
      home: CutFrameShell(session: session, services: fake.services, pickPaths: ({required folder}) async => picked),
    ),
  );
}
