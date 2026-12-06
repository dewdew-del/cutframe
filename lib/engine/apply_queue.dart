// Owner: Agent A (A6). Signatures are final; replace the bodies.
import '../models/clip.dart';
import 'apply_job.dart';

class ApplyProgress {
  final String path;
  final double fraction;
  final ApplyResult? result; // set once, when the clip is finished
  const ApplyProgress(this.path, this.fraction, [this.result]);
}

/// Trim-only jobs [fastSlots] at a time, re-encodes [reencodeSlots] at a time.
class ApplyQueue {
  ApplyQueue({
    required Future<ApplyResult> Function(Clip clip, void Function(double) onProgress) runOne,
    int fastSlots = 2,
    int reencodeSlots = 1,
  });

  Stream<ApplyProgress> get progress => throw UnimplementedError();

  /// Untouched clips → skipped without running. Results in input order.
  Future<List<ApplyResult>> run(List<Clip> clips) => throw UnimplementedError();

  /// No new jobs start; running ones finish.
  void cancel() => throw UnimplementedError();
}
