import 'package:cutframe/models/clip.dart';
import 'package:cutframe/models/light_params.dart';
import 'package:cutframe/models/probe_info.dart';
import 'package:flutter_test/flutter_test.dart';

const info = ProbeInfo(
  duration: Duration(seconds: 10),
  width: 1920,
  height: 1080,
  codec: 'h264',
  sizeBytes: 1000,
  fps: 30,
  isHdr: false,
  rotation: 0,
);

void main() {
  test('fromJson clamps and ignores junk', () {
    final p = LightParams.fromJson({'brightness': 5, 'contrast': 'x', 'shadows': double.nan});
    expect(p.brightness, 1);
    expect(p.contrast, 0);
    expect(p.shadows, 0);
    expect(LightParams.fromJson(p.toJson()), p);
  });

  test('an untouched clip', () {
    const c = Clip(path: 'a.mp4', info: info, onFixedDrive: true);
    expect(c.end, info.duration);
    expect(c.newLength, info.duration);
    expect(c.isEdited, isFalse);
    expect(c.needsReencode, isFalse);
  });

  test('light edit needs re-encode, trim does not', () {
    const lit = Clip(path: 'a.mp4', info: info, onFixedDrive: true, light: LightParams(brightness: 0.2));
    expect(lit.needsReencode, isTrue);
    const cut = Clip(
      path: 'a.mp4',
      info: info,
      onFixedDrive: true,
      trimStart: Duration(seconds: 2),
      trimEnd: Duration(seconds: 5),
    );
    expect(cut.isTrimmed, isTrue);
    expect(cut.needsReencode, isFalse);
    expect(cut.newLength, const Duration(seconds: 3));
  });

  test('withEdit keeps keyframes', () {
    const c = Clip(path: 'a.mp4', info: info, onFixedDrive: true, keyframes: [Duration.zero]);
    final e = c.withEdit((trimStart: const Duration(seconds: 1), trimEnd: null, light: LightParams.neutral));
    expect(e.keyframes, [Duration.zero]);
    expect(e.trimStart, const Duration(seconds: 1));
    expect(e.edit.trimStart, const Duration(seconds: 1));
  });
}
