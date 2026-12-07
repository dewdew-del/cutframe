import '../models/clip.dart';
import 'commands.dart';
import 'file_ops.dart';

enum ApplyOutcome { edited, skipped, failed }

class ApplyResult {
  final String path;
  final ApplyOutcome outcome;
  final String? message; // plain sentence for failed/skipped
  const ApplyResult(this.path, this.outcome, [this.message]);
}

/// Runs ffmpeg with [args]; calls [onTime] with progress; returns the exit code.
typedef RunFfmpeg = Future<int> Function(List<String> args, void Function(Duration done) onTime);

const _noRecycleBin = 'This drive has no Recycle Bin. Copy the clips to the laptop first.';
const _editFailed = 'The edit failed. The original is unchanged.';
const _lookedWrong = 'The edited file looked wrong, so it was not used. The original is unchanged.';
const _verifyTolerance = Duration(milliseconds: 500);

/// temp → verify → recycle → rename → restore dates. See the design's "Apply job".
Future<ApplyResult> applyClip(
  Clip clip, {
  required FileOps files,
  required RunFfmpeg ffmpeg,
  required Future<Duration> Function(String path) probeDuration,
  void Function(double fraction)? onProgress,
}) async {
  final path = clip.path;
  ApplyResult failed(String message) => ApplyResult(path, ApplyOutcome.failed, message);

  if (!clip.isEdited) return ApplyResult(path, ApplyOutcome.skipped);
  // Windows deletes for good on drives without a Recycle Bin, so never touch them.
  if (!clip.onFixedDrive || !await files.isOnFixedDrive(path).catchError((_) => false)) {
    return failed(_noRecycleBin);
  }
  if (clip.needsReencode && !canHoldH264(path)) return failed("This file type can't hold the edited video.");

  final FileTimes times;
  try {
    times = await files.readTimes(path); // before recycling, while the original is still here
  } catch (_) {
    return failed(_editFailed);
  }

  final temp = tempPathFor(path);
  final lengthUs = clip.newLength.inMicroseconds;
  try {
    final code = await ffmpeg(buildArgs(clip, temp), (done) {
      onProgress?.call(lengthUs <= 0 ? 0 : (done.inMicroseconds / lengthUs).clamp(0.0, 1.0));
    });
    if (code != 0) {
      await files.deleteIfExists(temp);
      return failed(_editFailed);
    }
  } catch (_) {
    await files.deleteIfExists(temp);
    return failed(_editFailed);
  }

  var ok = await files.sizeOf(temp) > 0;
  if (ok) {
    try {
      ok = ((await probeDuration(temp)) - clip.newLength).abs() <= _verifyTolerance;
    } catch (_) {
      ok = false;
    }
  }
  if (!ok) {
    await files.deleteIfExists(temp);
    return failed(_lookedWrong);
  }

  try {
    await files.recycle(path);
  } catch (_) {
    await files.deleteIfExists(temp);
    return failed('The file is open in another app. Close it and try again.');
  }

  try {
    await files.rename(temp, path);
  } catch (_) {
    // The original is already in the Recycle Bin, so the temp file is the only edited copy: keep it.
    return failed(
      'Could not rename the edited file. Your original is in the Recycle Bin; the edited copy is at $temp.',
    );
  }

  try {
    await files.writeTimes(path, times);
  } catch (_) {
    // The edit itself is done; wrong dates are not worth reporting it as failed.
  }
  onProgress?.call(1);
  return ApplyResult(path, ApplyOutcome.edited);
}
