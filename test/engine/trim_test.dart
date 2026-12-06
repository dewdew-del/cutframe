import 'package:cutframe/engine/trim.dart';
import 'package:flutter_test/flutter_test.dart';

Duration s(num v) => Duration(microseconds: (v * 1e6).round());

void main() {
  test('snapStart picks the keyframe at or before t', () {
    expect(snapStart(s(2.5), [s(0), s(2), s(4)]), s(2));
    expect(snapStart(s(2), [s(0), s(2), s(4)]), s(2));
    expect(snapStart(s(1), []), Duration.zero);
    expect(snapStart(s(0.5), [s(1)]), Duration.zero);
  });

  test('clampTrim keeps at least the minimum length', () {
    expect(clampTrim(s(9.8), s(10), s(10)), (start: s(9.5), end: s(10)));
    expect(clampTrim(s(3), s(3.2), s(10)).end, s(3.5));
    expect(clampTrim(s(-1), s(20), s(10)), (start: Duration.zero, end: s(10)));
  });

  test('a clip shorter than the minimum is kept whole', () {
    expect(clampTrim(s(0.1), s(0.2), s(0.3)), (start: Duration.zero, end: s(0.3)));
  });
}
