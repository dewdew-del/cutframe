import 'package:cutframe/engine/pool.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('never runs more than size at once', () async {
    final pool = Pool(2);
    var running = 0, peak = 0;
    await Future.wait([
      for (var i = 0; i < 6; i++)
        pool.run(() async {
          running++;
          if (running > peak) peak = running;
          await Future<void>.delayed(const Duration(milliseconds: 10));
          running--;
        }),
    ]);
    expect(peak, 2);
  });

  test('a failing task does not block the pool', () async {
    final pool = Pool(1);
    await expectLater(pool.run<void>(() async => throw StateError('x')), throwsStateError);
    expect(await pool.run(() async => 7), 7);
  });
}
