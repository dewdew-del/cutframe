// Run: flutter test integration_test/playback_test.dart -d windows
import 'dart:io';

import 'package:cutframe/engine/tools.dart';
import 'package:cutframe/player/mpv_playback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('MpvPlayback opens, seeks, steps and releases the file', (tester) async {
    MediaKit.ensureInitialized();
    final tools = FfTools.locate();
    final dir = await Directory.systemTemp.createTemp('cutframe_play');
    final input = "${dir.path}\\Clip ñ 'one'.mp4";
    final gen = await tools.run(tools.ffmpeg, [
      '-hide_banner', '-y', '-f', 'lavfi', '-i', 'testsrc2=size=320x180:rate=30', //
      '-t', '3', '-g', '30', '-pix_fmt', 'yuv420p', input,
    ]);
    expect(gen.exitCode, 0, reason: gen.stderr);

    final playback = MpvPlayback();
    await tester.pumpWidget(MaterialApp(home: SizedBox(width: 320, height: 180, child: Video(controller: playback.video))));

    // Pumps until [ok] holds; mpv reports on its own thread.
    Future<void> waitFor(bool Function() ok, String what) async {
      for (var i = 0; i < 100 && !ok(); i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(ok(), isTrue, reason: '$what (position ${playback.position.value})');
    }

    await playback.open(input);
    expect(playback.openPath, input);
    expect(playback.playing.value, isFalse);

    await playback.seek(const Duration(seconds: 1));
    await waitFor(() => (playback.position.value.inMilliseconds - 1000).abs() <= 100, 'position near 1 s');

    final before = playback.position.value;
    await playback.stepFrame(1);
    await waitFor(() => playback.position.value > before, 'frame step moves forward');
    expect(playback.playing.value, isFalse);

    await playback.release(input);
    expect(playback.openPath, isNull);
    // No lock left: the file can be replaced right away, as Apply does.
    await File(input).rename('${dir.path}\\renamed.mp4');

    await playback.dispose();
    await dir.delete(recursive: true);
  });
}
