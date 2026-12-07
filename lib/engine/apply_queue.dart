import 'dart:async';

import '../models/clip.dart';
import 'apply_job.dart';
import 'pool.dart';

class ApplyProgress {
  final String path;
  final double fraction;
  final ApplyResult? result; // set once, when the clip is finished
  const ApplyProgress(this.path, this.fraction, [this.result]);
}

/// Trim-only jobs [fastSlots] at a time, re-encodes [reencodeSlots] at a time.
/// One queue per Apply: [progress] closes when [run] ends.
class ApplyQueue {
  final Future<ApplyResult> Function(Clip clip, void Function(double) onProgress) runOne;
  final Pool _fast, _reencode;
  final _progress = StreamController<ApplyProgress>.broadcast();
  bool _cancelled = false;

  ApplyQueue({required this.runOne, int fastSlots = 2, int reencodeSlots = 1})
    : _fast = Pool(fastSlots),
      _reencode = Pool(reencodeSlots);

  Stream<ApplyProgress> get progress => _progress.stream;

  /// Untouched clips → skipped without running. Results in input order.
  Future<List<ApplyResult>> run(List<Clip> clips) async {
    final seen = <String>{};
    final results = await Future.wait([
      for (final clip in clips) _one(clip, firstTime: seen.add(clip.path.toLowerCase())),
    ]);
    await _progress.close();
    return results;
  }

  Future<ApplyResult> _one(Clip clip, {required bool firstTime}) async {
    ApplyResult finish(ApplyResult r) {
      _progress.add(ApplyProgress(clip.path, 1, r));
      return r;
    }

    // A path listed twice must never run twice.
    if (!clip.isEdited || !firstTime) return finish(ApplyResult(clip.path, ApplyOutcome.skipped));
    return (clip.needsReencode ? _reencode : _fast).run(() async {
      if (_cancelled) return finish(ApplyResult(clip.path, ApplyOutcome.skipped, 'Cancelled.'));
      _progress.add(ApplyProgress(clip.path, 0));
      try {
        return finish(await runOne(clip, (f) => _progress.add(ApplyProgress(clip.path, f))));
      } catch (_) {
        return finish(ApplyResult(clip.path, ApplyOutcome.failed, 'The edit failed. The original is unchanged.'));
      }
    });
  }

  /// No new jobs start; running ones finish.
  void cancel() => _cancelled = true;
}
