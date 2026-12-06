import '../models/light_params.dart';

// Slider strength. Tuned by eye; the preview and the output both use these.
const brightnessScale = 0.15; // eq brightness at slider 1
const contrastScale = 0.5; // eq contrast = 1 + this * slider
const endPointScale = 0.12; // how far Blacks/Whites move the curve ends
const midPointScale = 0.10; // how far Shadows/Highlights lift or drop their point

String _n(double v) => v.toStringAsFixed(4);

/// Master curve points from Shadows/Highlights/Whites/Blacks. A midpoint is only included
/// when its slider is non-zero; the two ends always are.
List<(double, double)> curvePoints(LightParams p) {
  final bl = p.blacks, w = p.whites;
  return [
    bl > 0 ? (0.0, endPointScale * bl) : (bl < 0 ? (-endPointScale * bl, 0.0) : (0.0, 0.0)),
    if (p.shadows != 0) (0.25, 0.25 + midPointScale * p.shadows),
    if (p.highlights != 0) (0.75, 0.75 + midPointScale * p.highlights),
    w > 0 ? (1 - endPointScale * w, 1.0) : (w < 0 ? (1.0, 1 + endPointScale * w) : (1.0, 1.0)),
  ];
}

/// The ffmpeg/mpv filter for [p], or null when there is nothing to do.
String? lightFilter(LightParams p) {
  if (p.isNeutral) return null;
  final parts = <String>[
    if (p.brightness != 0 || p.contrast != 0)
      'eq=brightness=${_n(brightnessScale * p.brightness)}:contrast=${_n(1 + contrastScale * p.contrast)}',
    if (p.shadows != 0 || p.highlights != 0 || p.whites != 0 || p.blacks != 0)
      "curves=master='${curvePoints(p).map((e) => '${_n(e.$1)}/${_n(e.$2)}').join(' ')}'",
  ];
  return parts.join(',');
}

/// Filter chain for the re-encode. Only called for light-edited clips.
String outputChain(LightParams p) => '${lightFilter(p)},format=yuv420p';

/// Value for mpv's `vf` property; '' clears it.
String mpvVf(LightParams p) {
  final f = lightFilter(p);
  return f == null ? '' : 'lavfi=[$f]';
}
