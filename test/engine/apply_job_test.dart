import 'package:cutframe/engine/apply_job.dart';
import 'package:cutframe/engine/commands.dart';
import 'package:cutframe/models/clip.dart';
import 'package:cutframe/models/light_params.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes.dart';

const path = r"D:\v\Clip ñ 'one'.mp4";
final temp = tempPathFor(path);

Clip trimmed([String p = path, bool fixed = true]) => clipFor(
  p,
  onFixedDrive: fixed,
).withEdit((trimStart: const Duration(seconds: 2), trimEnd: const Duration(seconds: 8), light: LightParams.neutral));

void main() {
  late FakeFileOps files;
  late int exitCode, outSize;
  late Duration outLength;
  late List<double> progress;

  setUp(() {
    files = FakeFileOps();
    exitCode = 0;
    outSize = 1000;
    outLength = const Duration(seconds: 6);
    progress = [];
  });

  Future<ApplyResult> run(Clip clip) => applyClip(
    clip,
    files: files,
    retryDelay: Duration.zero,
    ffmpeg: (args, onTime) async {
      files.calls.add('ffmpeg');
      expect(args.last, tempPathFor(clip.path));
      onTime(const Duration(seconds: 3));
      onTime(const Duration(seconds: 9)); // past the end: clamped
      if (outSize > 0) files.sizes[args.last] = outSize;
      return exitCode;
    },
    probeDuration: (p) async => outLength,
    onProgress: progress.add,
  );

  test('untouched → skipped, ffmpeg never called', () async {
    final r = await run(clipFor(path));
    expect(r.outcome, ApplyOutcome.skipped);
    expect(files.calls, isEmpty);
  });

  test('not on a fixed drive → failed, no file op called', () async {
    final r = await run(trimmed(path, false));
    expect(
      (r.outcome, r.message),
      (ApplyOutcome.failed, 'This drive has no Recycle Bin. Copy the clips to the laptop first.'),
    );
    expect(files.calls, isEmpty);
  });

  test('the drive is checked again even when the clip says fixed', () async {
    files.fixedDrive = false;
    final r = await run(trimmed());
    expect(r.message, 'This drive has no Recycle Bin. Copy the clips to the laptop first.');
    expect(files.calls, ['isOnFixedDrive']);
  });

  test('webm with a light edit → failed', () async {
    final c = clipFor(
      r'D:\v\a.webm',
    ).withEdit((trimStart: Duration.zero, trimEnd: null, light: const LightParams(brightness: 0.3)));
    final r = await run(c);
    expect((r.outcome, r.message), (ApplyOutcome.failed, "This file type can't hold the edited video."));
    expect(files.calls, isNot(contains('ffmpeg')));
  });

  test('ffmpeg exit 1 → temp deleted, no recycle', () async {
    exitCode = 1;
    final r = await run(trimmed());
    expect((r.outcome, r.message), (ApplyOutcome.failed, 'The edit failed. The original is unchanged.'));
    expect(files.calls, contains('delete $temp'));
    expect(files.calls.where((c) => c.startsWith('recycle')), isEmpty);
  });

  test('exit 0 but empty output → looked wrong, temp deleted', () async {
    outSize = 0;
    final r = await run(trimmed());
    expect(r.message, 'The edited file looked wrong, so it was not used. The original is unchanged.');
    expect(files.calls, contains('delete $temp'));
    expect(files.calls.where((c) => c.startsWith('recycle')), isEmpty);
  });

  test('exit 0 but 0.6 s short → looked wrong', () async {
    outLength = const Duration(milliseconds: 5400);
    final r = await run(trimmed());
    expect(
      (r.outcome, r.message),
      (ApplyOutcome.failed, 'The edited file looked wrong, so it was not used. The original is unchanged.'),
    );
    expect(files.calls, contains('delete $temp'));
    expect(files.calls.where((c) => c.startsWith('recycle')), isEmpty);
  });

  test('recycle fails → temp deleted, "open in another app"', () async {
    files.failRecycle = true;
    final r = await run(trimmed());
    expect((r.outcome, r.message), (ApplyOutcome.failed, 'The file is open in another app. Close it and try again.'));
    expect(files.calls.last, 'delete $temp');
  });

  test('rename fails → temp kept, its path in the message', () async {
    files.failRename = true;
    final r = await run(trimmed());
    expect(r.outcome, ApplyOutcome.failed);
    expect(
      r.message,
      'Could not rename the edited file. Your original is in the Recycle Bin; the edited copy is at $temp.',
    );
    expect(files.calls, isNot(contains('delete $temp')));
    expect(files.sizes[temp], 1000);
  });

  test('success → readTimes, ffmpeg, recycle, rename, writeTimes', () async {
    final r = await run(trimmed());
    expect((r.path, r.outcome, r.message), (path, ApplyOutcome.edited, null));
    expect(files.calls, [
      'isOnFixedDrive',
      'readTimes $path',
      'ffmpeg',
      'recycle $path',
      'rename $temp -> $path',
      'writeTimes $path',
    ]);
    expect(progress.first, 0.5);
    expect(progress.every((f) => f >= 0 && f <= 1), true);
    expect(progress.last, 1);
  });
}
