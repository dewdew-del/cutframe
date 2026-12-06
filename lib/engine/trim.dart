/// Shortest piece a trim may keep.
const minLength = Duration(milliseconds: 500);

/// Stream copy can only start on a keyframe: the largest keyframe at or before [t], else zero.
Duration snapStart(Duration t, List<Duration> keyframes) {
  var best = Duration.zero;
  for (final k in keyframes) {
    if (k <= t && k > best) best = k;
  }
  return best;
}

/// Keeps start/end inside the clip with at least [minLength] between them.
/// A clip shorter than [minLength] can't be trimmed and is kept whole.
({Duration start, Duration end}) clampTrim(Duration start, Duration end, Duration length) {
  if (length <= minLength) return (start: Duration.zero, end: length);
  final s = _clamp(start, Duration.zero, length - minLength);
  final e = _clamp(end, s + minLength, length);
  return (start: s, end: e);
}

Duration _clamp(Duration v, Duration lo, Duration hi) => v < lo ? lo : (v > hi ? hi : v);
