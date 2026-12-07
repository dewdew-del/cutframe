import 'package:cutframe/engine/apply_job.dart';
import 'package:cutframe/engine/apply_queue.dart';
import 'package:cutframe/models/clip.dart';
import 'package:cutframe/models/light_params.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes.dart';

Clip trimOnly(String p) =>
    clipFor(p).withEdit((trimStart: const Duration(seconds: 1), trimEnd: null, light: LightParams.neutral));
Clip lit(String p) =>
    clipFor(p).withEdit((trimStart: Duration.zero, trimEnd: null, light: const LightParams(brightness: 0.5)));

void main() {
  test('fast 2 at a time, re-encode 1 at a time, both at once', () async {
    var fast = 0, slow = 0, peakFast = 0, peakSlow = 0;
    var overlapped = false;
    final q = ApplyQueue(
      runOne: (clip, onProgress) async {
        clip.needsReencode ? slow++ : fast++;
        peakFast = fast > peakFast ? fast : peakFast;
        peakSlow = slow > peakSlow ? slow : peakSlow;
        if (fast > 0 && slow > 0) overlapped = true;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        clip.needsReencode ? slow-- : fast--;
        return ApplyResult(clip.path, ApplyOutcome.edited);
      },
    );
    final clips = [lit('l1'), for (var i = 0; i < 4; i++) trimOnly('t$i'), lit('l2')];
    final results = await q.run(clips);
    expect(results.map((r) => r.path), clips.map((c) => c.path));
    expect(results.every((r) => r.outcome == ApplyOutcome.edited), true);
    expect((peakFast, peakSlow, overlapped), (2, 1, true));
  });

  test('untouched clips are skipped without running', () async {
    final ran = <String>[];
    final q = ApplyQueue(
      runOne: (clip, _) async {
        ran.add(clip.path);
        return ApplyResult(clip.path, ApplyOutcome.edited);
      },
    );
    final results = await q.run([clipFor('a'), trimOnly('b')]);
    expect(ran, ['b']);
    expect(results.map((r) => r.outcome), [ApplyOutcome.skipped, ApplyOutcome.edited]);
  });

  test('cancel lets started jobs finish and skips the rest', () async {
    final started = <String>{};
    late ApplyQueue q;
    q = ApplyQueue(
      runOne: (clip, _) async {
        started.add(clip.path);
        if (started.length == 1) q.cancel();
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return ApplyResult(clip.path, ApplyOutcome.edited);
      },
    );
    final results = await q.run([for (var i = 0; i < 5; i++) trimOnly('t$i'), lit('l')]);
    expect(started.length, lessThan(6));
    for (final r in results) {
      if (started.contains(r.path)) {
        expect(r.outcome, ApplyOutcome.edited);
      } else {
        expect((r.outcome, r.message), (ApplyOutcome.skipped, 'Cancelled.'));
      }
    }
  });

  test('progress carries a result exactly once per clip', () async {
    final q = ApplyQueue(
      runOne: (clip, onProgress) async {
        onProgress(0.5);
        if (clip.path == 'boom') throw StateError('x');
        return ApplyResult(clip.path, ApplyOutcome.edited);
      },
    );
    final events = <ApplyProgress>[];
    final sub = q.progress.listen(events.add);
    final results = await q.run([trimOnly('a'), clipFor('b'), lit('c'), trimOnly('boom')]);
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();

    final withResult = events.where((e) => e.result != null).map((e) => e.path).toList()..sort();
    expect(withResult, ['a', 'b', 'boom', 'c']);
    expect(events.any((e) => e.path == 'a' && e.fraction == 0.5 && e.result == null), true);
    expect(results.last.outcome, ApplyOutcome.failed);
    expect(results.last.message, 'The edit failed. The original is unchanged.');
  });
}
