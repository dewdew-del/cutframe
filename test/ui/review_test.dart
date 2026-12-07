import 'package:cutframe/models/clip.dart';
import 'package:cutframe/models/light_params.dart';
import 'package:cutframe/models/probe_info.dart';
import 'package:cutframe/session.dart';
import 'package:cutframe/ui/review_view.dart';
import 'package:cutframe/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes.dart';
import 'fake_services.dart';

Clip hdr(String path) {
  final c = clipFor(path);
  final i = c.info;
  return Clip(
    path: path,
    onFixedDrive: true,
    info: ProbeInfo(
      duration: i.duration,
      width: i.width,
      height: i.height,
      codec: 'hevc',
      sizeBytes: i.sizeBytes,
      fps: i.fps,
      isHdr: true,
      rotation: 0,
    ),
  );
}

/// trim.mp4 trimmed, light.mp4 light edited, hdr.mp4 HDR + light, usb.mp4 trimmed on a USB
/// stick, plain.mp4 untouched.
Future<(Session, List<String>)> pumpReview(WidgetTester tester) async {
  laptopWindow(tester);
  final session = Session()
    ..addClips([
      clipFor('trim.mp4', length: s(30)),
      clipFor('light.mp4'),
      hdr('hdr.mp4'),
      clipFor('usb.mp4', onFixedDrive: false),
      clipFor('plain.mp4'),
      hdr('hdr-trim.mp4'),
    ]);
  session.setTrimEnd(s(12.4));
  session.select(1);
  session.commitLight(const LightParams(brightness: 0.2));
  session.select(2);
  session.commitLight(const LightParams(brightness: 0.2));
  session.select(3);
  session.setTrimEnd(s(5));
  session.select(5);
  session.setTrimEnd(s(5));
  session.select(0);
  final opened = <String>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: cutFrameTheme,
      home: Scaffold(body: ReviewView(session: session, onOpenInEdit: () => opened.add('edit'))),
    ),
  );
  return (session, opened);
}

Finder tile(String name) => find.ancestor(of: find.text(name), matching: find.byType(ReviewTile));

Set<String> tagsOf(WidgetTester tester, String name) {
  const tags = {'re-encode', 'HDR: light edit may change colours', "Can't apply: no Recycle Bin on this drive", 'skipped'};
  return {
    for (final t in tags)
      if (find.descendant(of: tile(name), matching: find.text(t)).evaluate().isNotEmpty) t,
  };
}

void main() {
  testWidgets('each tag shows under exactly its condition', (tester) async {
    await pumpReview(tester);
    expect(tagsOf(tester, 'trim.mp4'), isEmpty);
    expect(tagsOf(tester, 'light.mp4'), {'re-encode'});
    expect(tagsOf(tester, 'hdr.mp4'), {'re-encode', 'HDR: light edit may change colours'});
    expect(tagsOf(tester, 'hdr-trim.mp4'), isEmpty);
    expect(tagsOf(tester, 'usb.mp4'), {"Can't apply: no Recycle Bin on this drive"});
    expect(tagsOf(tester, 'plain.mp4'), {'skipped'});
  });

  testWidgets('old → new length and the header counts', (tester) async {
    await pumpReview(tester);
    expect(find.descendant(of: tile('trim.mp4'), matching: find.text('0:30.0 → 0:12.4')), findsOneWidget);
    expect(find.text("4 to apply · 2 re-encode · 1 untouched · 1 can't apply"), findsOneWidget);
    expect(countBatch([clipFor('a.mp4')]), (apply: 0, reencode: 0, untouched: 1, blocked: 0));
  });

  testWidgets('untouched tiles are faded', (tester) async {
    await pumpReview(tester);
    double opacity(String n) =>
        tester.widget<Opacity>(find.descendant(of: tile(n), matching: find.byType(Opacity)).first).opacity;
    expect(opacity('plain.mp4'), lessThan(1));
    expect(opacity('trim.mp4'), 1);
  });

  testWidgets('tapping a tile selects it and goes to Edit', (tester) async {
    final (session, opened) = await pumpReview(tester);
    await tester.tap(tile('light.mp4'));
    await tester.pump();
    expect(session.selectedIndex, 1);
    expect(opened, ['edit']);
  });
}
