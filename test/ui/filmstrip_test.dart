import 'package:cutframe/models/light_params.dart';
import 'package:cutframe/session.dart';
import 'package:cutframe/ui/filmstrip.dart';
import 'package:cutframe/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes.dart';
import 'fake_services.dart';

Future<Session> pumpStrip(WidgetTester tester) async {
  laptopWindow(tester);
  final session = Session()..addClips([clipFor('a.mp4'), clipFor('b.mp4'), clipFor('c.mp4')]);
  await tester.pumpWidget(
    MaterialApp(
      theme: cutFrameTheme,
      home: Scaffold(body: Align(alignment: Alignment.bottomCenter, child: Filmstrip(session: session))),
    ),
  );
  return session;
}

FilledButton nextButton(WidgetTester tester) =>
    tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Next'));

void main() {
  testWidgets('marks show a cut for trims and a sun for light edits', (tester) async {
    final session = await pumpStrip(tester);
    expect(find.byIcon(Icons.content_cut), findsNothing);
    session.setTrimEnd(s(5));
    session.select(1);
    session.commitLight(const LightParams(brightness: 0.3));
    await tester.pump();
    final tileA = find.byType(FilmstripTile).at(0), tileB = find.byType(FilmstripTile).at(1);
    expect(find.descendant(of: tileA, matching: find.byIcon(Icons.content_cut)), findsOneWidget);
    expect(find.descendant(of: tileA, matching: find.byIcon(Icons.wb_sunny)), findsNothing);
    expect(find.descendant(of: tileB, matching: find.byIcon(Icons.wb_sunny)), findsOneWidget);
    expect(find.descendant(of: tileB, matching: find.byIcon(Icons.content_cut)), findsNothing);
  });

  testWidgets('counter follows next() and Next is disabled on the last clip', (tester) async {
    final session = await pumpStrip(tester);
    expect(find.text('1 / 3'), findsOneWidget);
    session.next();
    await tester.pump();
    expect(find.text('2 / 3'), findsOneWidget);
    expect(nextButton(tester).onPressed, isNotNull);
    await tester.tap(find.text('Next'));
    await tester.pump();
    expect(session.selectedIndex, 2);
    expect(nextButton(tester).onPressed, isNull);
  });

  testWidgets('tapping a tile selects it', (tester) async {
    final session = await pumpStrip(tester);
    await tester.tap(find.byType(FilmstripTile).at(2));
    await tester.pump();
    expect(session.selectedIndex, 2);
  });
}
