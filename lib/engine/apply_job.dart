// Owner: Agent A (A5). Signatures are final; replace the bodies.
import '../models/clip.dart';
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

/// temp → verify → recycle → rename → restore dates. See the design's "Apply job".
Future<ApplyResult> applyClip(
  Clip clip, {
  required FileOps files,
  required RunFfmpeg ffmpeg,
  required Future<Duration> Function(String path) probeDuration,
  void Function(double fraction)? onProgress,
}) => throw UnimplementedError();
