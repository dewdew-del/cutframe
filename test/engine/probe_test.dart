import 'dart:io';

import 'package:cutframe/engine/probe.dart';
import 'package:cutframe/engine/tools.dart';
import 'package:flutter_test/flutter_test.dart';

String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

Matcher failsWith(String reason) => throwsA(isA<ProbeFailure>().having((e) => e.reason, 'reason', reason));

void main() {
  test('phone clip rotated -90 reads as 270', () {
    final info = parseProbeJson(fixture('probe_phone_rotated.json'), 1234);
    expect(info.rotation, 270);
    expect(info.isHdr, false);
    expect(info.codec, 'h264');
    expect((info.width, info.height), (320, 240));
    expect(info.duration, const Duration(seconds: 2));
    expect(info.fps, 30);
    expect(info.sizeBytes, 1234);
  });

  test('HLG clip is HDR', () {
    expect(parseProbeJson(fixture('probe_hlg.json'), 1).isHdr, true);
  });

  test('audio only is not a video', () {
    expect(() => parseProbeJson(fixture('probe_audio_only.json'), 1), failsWith('No video in this file.'));
  });

  test('a jpeg is a picture', () {
    expect(() => parseProbeJson(fixture('probe_picture.json'), 1), failsWith('This is a picture, not a video.'));
  });

  test('broken JSON fails plainly', () {
    expect(() => parseProbeJson('not json', 1), throwsA(isA<ProbeFailure>()));
  });

  test('keyframe csv keeps K rows, sorted', () {
    expect(parseKeyframeCsv('0.000000,K__\n0.033,___\n2.002,K_\n'), [
      Duration.zero,
      const Duration(milliseconds: 2002),
    ]);
    expect(parseKeyframeCsv('4.0,K_\nN/A,K_\n1.5,K_\n'), [
      const Duration(milliseconds: 1500),
      const Duration(seconds: 4),
    ]);
  });

  group('real ffprobe', () {
    late Directory dir;
    setUpAll(() async {
      dir = await Directory.systemTemp.createTemp('cutframe_probe_');
      final r = await Process.run('ffmpeg', [
        '-v', 'error', '-f', 'lavfi', '-i', 'testsrc2=size=320x240:rate=30', '-t', '3', //
        '-g', '30', '-pix_fmt', 'yuv420p', '${dir.path}/Clip ñ \'one\'.mp4',
      ]);
      expect(r.exitCode, 0, reason: '${r.stderr}');
    });
    tearDownAll(() => dir.delete(recursive: true));

    test('probe and keyframes on a path with ñ and an apostrophe', () async {
      final tools = FfTools.locate();
      final path = '${dir.path}${Platform.pathSeparator}Clip ñ \'one\'.mp4';
      final info = await probe(tools, path);
      expect(info.duration.inMilliseconds, closeTo(3000, 50));
      expect(info.sizeBytes, File(path).lengthSync());
      expect(await readKeyframes(tools, path), [Duration.zero, const Duration(seconds: 1), const Duration(seconds: 2)]);
    });

    test('a missing file fails plainly', () async {
      expect(probe(FfTools.locate(), '${dir.path}/nope.mp4'), throwsA(isA<ProbeFailure>()));
    });
  });
}
