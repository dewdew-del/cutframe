import 'package:cutframe/engine/filters.dart';
import 'package:cutframe/models/light_params.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('neutral light has no filter', () {
    expect(lightFilter(LightParams.neutral), isNull);
    expect(mpvVf(LightParams.neutral), '');
  });

  test('brightness and contrast map to eq', () {
    expect(lightFilter(const LightParams(brightness: 1)), 'eq=brightness=0.1500:contrast=1.0000');
    expect(lightFilter(const LightParams(contrast: -1)), 'eq=brightness=0.0000:contrast=0.5000');
  });

  test('shadows map to a curves point', () {
    expect(
      lightFilter(const LightParams(shadows: 1)),
      "curves=master='0.0000/0.0000 0.2500/0.3500 1.0000/1.0000'",
    );
  });

  test('all four curve sliders at their extremes', () {
    final pts = curvePoints(const LightParams(blacks: -1, whites: -1, shadows: 1, highlights: -1));
    const want = [(0.12, 0.0), (0.25, 0.35), (0.75, 0.65), (1.0, 0.88)];
    expect(pts.length, want.length);
    for (var i = 0; i < want.length; i++) {
      expect(pts[i].$1, closeTo(want[i].$1, 1e-9));
      expect(pts[i].$2, closeTo(want[i].$2, 1e-9));
    }
  });

  test('curve x strictly increasing and y in range', () {
    const vals = [-1.0, -0.5, 0.0, 0.5, 1.0];
    for (final bl in vals) {
      for (final s in vals) {
        for (final h in vals) {
          for (final w in vals) {
            final pts = curvePoints(LightParams(blacks: bl, shadows: s, highlights: h, whites: w));
            for (var i = 0; i < pts.length; i++) {
              expect(pts[i].$2, inInclusiveRange(0, 1));
              if (i > 0) expect(pts[i].$1, greaterThan(pts[i - 1].$1));
            }
          }
        }
      }
    }
  });

  test('output chain ends with yuv420p', () {
    final chain = outputChain(const LightParams(brightness: 0.5, highlights: 0.5));
    expect(chain, startsWith('eq='));
    expect(chain, contains(',curves='));
    expect(chain, endsWith(',format=yuv420p'));
  });

  test('mpv vf wraps the filter in lavfi', () {
    expect(mpvVf(const LightParams(brightness: 1)), 'lavfi=[eq=brightness=0.1500:contrast=1.0000]');
  });
}
