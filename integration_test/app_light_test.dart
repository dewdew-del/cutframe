// Real app, real sliders: dragging Brightness must change mpv's vf and the picture.
// Run: flutter test integration_test/app_light_test.dart -d windows
import 'dart:io';

import 'package:cutframe/engine/tools.dart';
import 'package:cutframe/main.dart';
import 'package:cutframe/player/mpv_playback.dart';
import 'package:cutframe/session.dart';
import 'package:cutframe/ui/labeled_slider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as p;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('dragging Brightness reaches the player', (tester) async {
    MediaKit.ensureInitialized();
    final tools = FfTools.locate();
    final dir = await Directory.systemTemp.createTemp('cutframe_applight');
    final clip = p.join(dir.path, 'clip.mp4');
    final gen = await tools.run(tools.ffmpeg, [
      '-y', '-f', 'lavfi', '-i', 'testsrc2=size=1280x720:rate=30', '-t', '3', '-pix_fmt', 'yuv420p', clip,
    ]);
    expect(gen.exitCode, 0, reason: gen.stderr);

    final session = Session();
    final services = buildServices(tools, session, p.join(dir.path, 'work'));
    await tester.binding.setSurfaceSize(const Size(1366, 800));
    await tester.pumpWidget(CutFrameApp(session: session, services: services, tools: tools));
    final result = await tester.runAsync(() => services.importPaths([clip]));
    session.addClips(result!.clips);
    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
      }
    }

    await settle();
    final mpv = (services.playback as MpvPlayback).debugPlayer.platform as NativePlayer;
    final slider = find.ancestor(of: find.text('Brightness'), matching: find.byType(LabeledSlider));
    expect(slider, findsOneWidget);
    final track = find.descendant(of: slider, matching: find.byType(Slider));
    await tester.drag(track, const Offset(400, 0));
    await settle();

    // ignore: avoid_print
    print('light ${session.selected!.light.toJson()}');
    // ignore: avoid_print
    print('vf "${await tester.runAsync(() => mpv.getProperty('vf'))}"');
    expect(session.selected!.light.brightness, greaterThan(0));
    expect(await tester.runAsync(() => mpv.getProperty('vf')), contains('eq='));

    await tester.runAsync(services.playback.dispose);
    await dir.delete(recursive: true);
  });
}
