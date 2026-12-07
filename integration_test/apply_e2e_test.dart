// Real ffmpeg + real file ops on generated clips; only the Recycle Bin is faked (moved to a "bin" folder).
// Run: flutter test integration_test/apply_e2e_test.dart -d windows
import 'dart:io';

import 'package:cutframe/engine/apply_job.dart';
import 'package:cutframe/engine/commands.dart';
import 'package:cutframe/engine/file_ops.dart';
import 'package:cutframe/engine/probe.dart';
import 'package:cutframe/engine/tools.dart';
import 'package:cutframe/engine/win_file_ops.dart';
import 'package:cutframe/models/clip.dart';
import 'package:cutframe/models/light_params.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;

/// Real WinFileOps, except recycle moves the file into [bin].
class BinFileOps implements FileOps {
  final String bin;
  const BinFileOps(this.bin);
  static const _real = WinFileOps();
  @override
  Future<bool> isOnFixedDrive(String path) => _real.isOnFixedDrive(path);
  @override
  Future<FileTimes> readTimes(String path) => _real.readTimes(path);
  @override
  Future<void> writeTimes(String path, FileTimes t) => _real.writeTimes(path, t);
  @override
  Future<void> recycle(String path) async => File(path).rename(p.join(bin, p.basename(path)));
  @override
  Future<void> rename(String from, String to) => _real.rename(from, to);
  @override
  Future<void> deleteIfExists(String path) => _real.deleteIfExists(path);
  @override
  Future<int> sizeOf(String path) => _real.sizeOf(path);
}

Duration s(num v) => Duration(microseconds: (v * 1e6).round());

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final tools = FfTools.locate();
  late Directory dir, bin;
  late BinFileOps files;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('cutframe_e2e');
    bin = await Directory(p.join(dir.path, 'bin')).create();
    files = BinFileOps(bin.path);
  });
  tearDown(() => dir.delete(recursive: true));

  Future<String> make(String name, {List<String> before = const [], String? from}) async {
    final out = p.join(dir.path, name);
    final args = from != null
        ? ['-y', ...before, '-i', from, '-c', 'copy', out]
        : [
            '-y', '-f', 'lavfi', '-i', 'testsrc2=size=640x360:rate=30', '-f', 'lavfi', '-i', 'sine=frequency=440', //
            '-t', '6', '-g', '30', '-pix_fmt', 'yuv420p', '-c:v', 'libx264', '-c:a', 'aac', '-shortest', out,
          ];
    final r = await tools.run(tools.ffmpeg, args);
    expect(r.exitCode, 0, reason: r.stderr);
    return out;
  }

  Future<ApplyResult> apply(Clip clip) => applyClip(
    clip,
    files: files,
    probeDuration: (path) async => (await probe(tools, path)).duration,
    ffmpeg: (args, onTime) async => (await tools.run(tools.ffmpeg, args)).exitCode,
  );

  Future<Clip> clipOf(String path, {Duration? start, Duration? end, LightParams light = LightParams.neutral}) async {
    final info = await probe(tools, path);
    final kfs = await readKeyframes(tools, path);
    return Clip(path: path, info: info, onFixedDrive: true, keyframes: kfs)
        .withEdit((trimStart: start ?? Duration.zero, trimEnd: end, light: light));
  }

  Future<List<String>> streams(String path) async {
    final r = await tools.run(tools.ffprobe, ['-v', 'error', '-show_entries', 'stream=codec_type,codec_name', '-of', 'csv=p=0', path]);
    return r.stdout.trim().split(RegExp(r'\r?\n'));
  }

  void noTempLeft() =>
      expect(dir.listSync().where((e) => e.path.contains('.cutframe.tmp.')), isEmpty, reason: 'temp file left behind');

  test('trim-only: in place, ~3 s, streams and modified time kept, original in the bin', () async {
    final path = await make("Clip ñ 'one'.mp4");
    final old = DateTime(2025, 3, 4, 5, 6, 7);
    await File(path).setLastModified(old);
    final r = await apply(await clipOf(path, start: s(1), end: s(4)));
    expect(r.outcome, ApplyOutcome.edited, reason: r.message);
    final info = await probe(tools, path);
    expect(info.duration.inMilliseconds, closeTo(3000, 500));
    expect(await streams(path), ['h264,video', 'aac,audio']);
    expect((await File(path).lastModified()).difference(old).inSeconds.abs(), lessThanOrEqualTo(1));
    expect(File(p.join(bin.path, p.basename(path))).existsSync(), isTrue);
    noTempLeft();
  });

  test('light edit: re-encoded to h264, right length, audio copied', () async {
    final path = await make('lit.mp4');
    final r = await apply(await clipOf(path, start: s(2), light: const LightParams(brightness: 0.5, shadows: 0.3)));
    expect(r.outcome, ApplyOutcome.edited, reason: r.message);
    expect((await probe(tools, path)).duration.inMilliseconds, closeTo(4000, 500));
    expect(await streams(path), ['h264,video', 'aac,audio']);
    noTempLeft();
  });

  test('rotation: kept by trim-only, baked in by a light edit', () async {
    final src = await make('src.mp4');
    final cut = await make('rot_cut.mp4', before: ['-display_rotation', '90'], from: src);
    final lit = await make('rot_lit.mp4', before: ['-display_rotation', '90'], from: src);
    expect((await probe(tools, cut)).rotation, isNot(0));

    expect((await apply(await clipOf(cut, start: s(1)))).outcome, ApplyOutcome.edited);
    expect((await probe(tools, cut)).rotation, isNot(0));

    expect((await apply(await clipOf(lit, light: const LightParams(contrast: 0.3)))).outcome, ApplyOutcome.edited);
    final info = await probe(tools, lit);
    final portrait = info.rotation % 180 == 0 ? info.height > info.width : info.width > info.height;
    expect(portrait, isTrue, reason: 'light-edited clip should still display portrait');
    noTempLeft();
  });

  test('Canon-style timecode track: trim-only and light edit both work, timecode kept', () async {
    final src = await make('src.mp4');
    for (final (name, light) in [('tc_cut.mp4', LightParams.neutral), ('tc_lit.mp4', const LightParams(brightness: 0.3))]) {
      final path = p.join(dir.path, name);
      final gen = await tools.run(tools.ffmpeg, ['-y', '-i', src, '-map', '0', '-c', 'copy', '-timecode', '21:18:56:24', path]);
      expect(gen.exitCode, 0, reason: gen.stderr);
      expect(await streams(path), contains(endsWith('data')), reason: 'test clip should have a data track');
      final r = await apply(await clipOf(path, start: s(1), end: s(4), light: light));
      expect(r.outcome, ApplyOutcome.edited, reason: '$name: ${r.message}');
      final tc = await tools.run(tools.ffprobe, ['-v', 'error', '-show_entries', 'stream_tags=timecode', '-of', 'csv=p=0', path]);
      expect(tc.stdout, contains(':'), reason: '$name lost its timecode');
    }
    noTempLeft();
  });

  test('a .webm with a light edit fails and the original is untouched', () async {
    final path = p.join(dir.path, 'clip.webm');
    final gen = await tools.run(tools.ffmpeg, [
      '-y', '-f', 'lavfi', '-i', 'testsrc2=size=320x180:rate=30', '-t', '2', '-c:v', 'libvpx', '-b:v', '200k', path,
    ]);
    expect(gen.exitCode, 0, reason: gen.stderr);
    final before = await File(path).readAsBytes();
    final r = await apply(await clipOf(path, light: const LightParams(brightness: 0.4)));
    expect(r.outcome, ApplyOutcome.failed);
    expect(r.message, "This file type can't hold the edited video.");
    expect(await File(path).readAsBytes(), before);
    expect(tempPathFor(path), isNot(path));
    noTempLeft();
  });
}
