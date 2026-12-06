/// Light slider values for one clip. Every field is -1..1; neutral is 0.
class LightParams {
  final double brightness, contrast, shadows, highlights, whites, blacks;

  const LightParams({
    this.brightness = 0,
    this.contrast = 0,
    this.shadows = 0,
    this.highlights = 0,
    this.whites = 0,
    this.blacks = 0,
  });

  static const neutral = LightParams();

  bool get isNeutral => this == neutral;

  LightParams copyWith({
    double? brightness,
    double? contrast,
    double? shadows,
    double? highlights,
    double? whites,
    double? blacks,
  }) => LightParams(
    brightness: brightness ?? this.brightness,
    contrast: contrast ?? this.contrast,
    shadows: shadows ?? this.shadows,
    highlights: highlights ?? this.highlights,
    whites: whites ?? this.whites,
    blacks: blacks ?? this.blacks,
  );

  List<double> get _values => [brightness, contrast, shadows, highlights, whites, blacks];

  Map<String, dynamic> toJson() => {
    'brightness': brightness,
    'contrast': contrast,
    'shadows': shadows,
    'highlights': highlights,
    'whites': whites,
    'blacks': blacks,
  };

  /// Missing or non-numeric keys become 0 and values are clamped, so bad input can't push a slider out of range.
  factory LightParams.fromJson(Map<String, dynamic> json) {
    double v(String key) {
      final x = json[key];
      return x is num && x.isFinite ? x.toDouble().clamp(-1.0, 1.0) : 0;
    }

    return LightParams(
      brightness: v('brightness'),
      contrast: v('contrast'),
      shadows: v('shadows'),
      highlights: v('highlights'),
      whites: v('whites'),
      blacks: v('blacks'),
    );
  }

  @override
  bool operator ==(Object other) {
    if (other is! LightParams) return false;
    final a = _values, b = other._values;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(_values);
}
