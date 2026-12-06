// Spike / gate: the live mpv preview of a light edit must match what ffmpeg writes.
// Run: flutter test integration_test/preview_match_test.dart -d windows
import 'dart:io';
import 'dart:typed_data';

import 'package:cutframe/engine/filters.dart';
import 'package:cutframe/engine/tools.dart';
import 'package:cutframe/models/light_params.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// Mean absolute RGB difference (0..255) after shrinking both to 160x90.
double diff(Uint8List a, Uint8List b) {
  img.Image small(Uint8List bytes) => img.copyResize(img.decodeImage(bytes)!, width: 160, height: 90);
  final x = small(a), y = small(b);
  var sum = 0.0;
  for (var j = 0; j < 90; j++) {
    for (var i = 0; i < 160; i++) {
      final p = x.getPixel(i, j), q = y.getPixel(i, j);
      sum += (p.r - q.r).abs() + (p.g - q.g).abs() + (p.b - q.b).abs();
    }
  }
  return sum / (160 * 90 * 3);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('mpv preview matches ffmpeg output', (tester) async {
    MediaKit.ensureInitialized();
    final tools = FfTools.locate();
    final dir = await Directory.systemTemp.createTemp('cutframe_spike');
    final input = '${dir.path}\\in.mp4', output = '${dir.path}\\out.png';
    const p = LightParams(brightness: 0.6, contrast: 0.4, shadows: 0.5, whites: -0.5);

    final gen = await tools.run(tools.ffmpeg, [
      '-hide_banner', '-y', '-f', 'lavfi', '-i', 'testsrc2=size=640x360:rate=30', //
      '-t', '3', '-pix_fmt', 'yuv420p', input,
    ]);
    expect(gen.exitCode, 0, reason: gen.stderr);

    final out = await tools.run(tools.ffmpeg, [
      '-hide_banner', '-y', '-ss', '1', '-i', input, '-frames:v', '1', '-vf', outputChain(p), output,
    ]);
    expect(out.exitCode, 0, reason: out.stderr);

    final player = Player();
    final controller = VideoController(player);
    await tester.pumpWidget(MaterialApp(home: SizedBox(width: 640, height: 360, child: Video(controller: controller))));
    final mpv = player.platform as NativePlayer;
    await mpv.setProperty('hwdec', 'auto-copy');
    await player.open(Media(input), play: false);
    await player.stream.duration.firstWhere((d) => d > Duration.zero);

    Future<Uint8List> shotAt(String vf) async {
      await mpv.setProperty('vf', vf);
      await player.seek(const Duration(seconds: 1));
      // let mpv decode and filter the frame; pump so the texture updates too
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      return (await player.screenshot(format: 'image/png'))!;
    }

    final preview = await shotAt(mpvVf(p));
    final neutral = await shotAt('');
    final rendered = await File(output).readAsBytes();

    final dPreviewOutput = diff(preview, rendered), dPreviewNeutral = diff(preview, neutral);
    // ignore: avoid_print
    print('preview vs output: ${dPreviewOutput.toStringAsFixed(2)}, preview vs neutral: ${dPreviewNeutral.toStringAsFixed(2)}');
    await File('${dir.path}\\preview.png').writeAsBytes(preview);
    // ignore: avoid_print
    print('frames saved in ${dir.path}');

    expect(dPreviewNeutral, greaterThan(20), reason: 'the filter did not change the preview');
    expect(dPreviewOutput, lessThan(8), reason: 'preview and output differ');

    await player.dispose();
  });
}
