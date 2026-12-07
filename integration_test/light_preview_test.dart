// The real MpvPlayback must show a light edit in the preview (regression: hwdec was reset by VideoController).
// Run: flutter test integration_test/light_preview_test.dart -d windows
import 'dart:io';
import 'dart:typed_data';

import 'package:cutframe/engine/tools.dart';
import 'package:cutframe/models/light_params.dart';
import 'package:cutframe/player/mpv_playback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

double meanLuma(Uint8List png) {
  final im = img.copyResize(img.decodeImage(png)!, width: 64, height: 36);
  var sum = 0.0;
  for (final px in im) {
    sum += (px.r + px.g + px.b) / 3;
  }
  return sum / (64 * 36);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('brightness changes the preview through MpvPlayback', (tester) async {
    MediaKit.ensureInitialized();
    final tools = FfTools.locate();
    final dir = await Directory.systemTemp.createTemp('cutframe_light');
    final clip = '${dir.path}\\clip.mp4';
    final gen = await tools.run(tools.ffmpeg, [
      '-y', '-f', 'lavfi', '-i', 'testsrc2=size=1280x720:rate=30', '-t', '3', '-pix_fmt', 'yuv420p10le', '-c:v', 'libx265', '-tag:v', 'hvc1', clip, // like a phone clip: HEVC 10-bit
    ]);
    expect(gen.exitCode, 0, reason: gen.stderr);

    final playback = MpvPlayback();
    // same order as the app: the Video widget (and its controller) is built after the player exists
    await tester.pumpWidget(MaterialApp(home: SizedBox(width: 640, height: 360, child: Video(controller: playback.video))));
    await tester.runAsync(() => playback.open(clip));
    await tester.runAsync(() => playback.seek(const Duration(seconds: 1)));
    // paused, no seek after the light change: what the user does with a slider

    Future<double> shot() async {
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
      }
      final player = playback.debugPlayer;
      final png = await tester.runAsync<Uint8List?>(() => player.screenshot(format: "image/png"));
      return meanLuma(png!);
    }

    final plain = await shot();
    await tester.runAsync(() => playback.setLight(const LightParams(brightness: 1)));
    final bright = await shot();
    // ignore: avoid_print
    // ignore: avoid_print
    print('hwdec ${await tester.runAsync(() => (playback.debugPlayer.platform as NativePlayer).getProperty('hwdec-current'))}');
    // ignore: avoid_print
    print('luma plain ${plain.toStringAsFixed(1)} bright ${bright.toStringAsFixed(1)}');
    expect(bright - plain, greaterThan(15), reason: 'brightness did not reach the preview');

    await tester.runAsync(playback.dispose);
    await dir.delete(recursive: true);
  });
}
