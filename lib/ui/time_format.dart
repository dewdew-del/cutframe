/// `m:ss.mmm` (or fewer decimals): 83.5 s → `1:23.500`. Rounded; negative counts as 0.
String formatTime(Duration d, {int decimals = 3}) {
  final dec = decimals.clamp(0, 3);
  final perSecond = [1, 10, 100, 1000][dec];
  final units = ((d.isNegative ? 0 : d.inMicroseconds) * perSecond / 1000000).round();
  final seconds = units ~/ perSecond;
  final ss = (seconds % 60).toString().padLeft(2, '0');
  final tail = dec == 0 ? '' : '.${(units % perSecond).toString().padLeft(dec, '0')}';
  return '${seconds ~/ 60}:$ss$tail';
}

final _whole = RegExp(r'^\d+$');
final _decimal = RegExp(r'^\d+(\.\d*)?$');

/// Reads `83.5`, `1:23.5` or `1:01:23.5`. null when it isn't a time (letters, minus sign, empty).
Duration? parseTime(String text) {
  final parts = text.trim().split(':');
  if (parts.length > 3 || !_decimal.hasMatch(parts.last)) return null;
  if (parts.take(parts.length - 1).any((p) => !_whole.hasMatch(p))) return null;
  var seconds = double.parse(parts.last);
  for (var i = parts.length - 2, scale = 60; i >= 0; i--, scale *= 60) {
    seconds += int.parse(parts[i]) * scale;
  }
  return Duration(microseconds: (seconds * 1e6).round());
}
