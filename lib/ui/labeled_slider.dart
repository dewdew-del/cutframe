import 'package:flutter/material.dart';

import 'theme.dart';

/// Copied from PressFrame's slider_group.dart: label on the left, a small value box on the
/// right, and a thin track with a triangle marker. Double-click or double-tap resets it.
class LabeledSlider extends StatefulWidget {
  final String label;
  final double min, max, value;
  final bool enabled;
  final ValueChanged<double> onChanged, onChangeEnd;
  final String Function(double)? format;
  final double resetValue; // what a double-tap goes back to

  const LabeledSlider({
    super.key,
    required this.label,
    required this.min,
    required this.max,
    required this.value,
    required this.onChanged,
    required this.onChangeEnd,
    this.enabled = true,
    this.format,
    this.resetValue = 0,
  });

  @override
  State<LabeledSlider> createState() => _LabeledSliderState();
}

class _LabeledSliderState extends State<LabeledSlider> {
  double? _dragging; // shown while the thumb is held, so the panel need not rebuild

  String _text(double v) {
    if (widget.format != null) return widget.format!(v);
    final s = v.toStringAsFixed(2);
    return v > 0 ? '+$s' : s;
  }

  @override
  Widget build(BuildContext context) {
    final value = (_dragging ?? widget.value).clamp(widget.min, widget.max).toDouble();
    final reset = widget.resetValue.clamp(widget.min, widget.max).toDouble();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(widget.label, style: const TextStyle(fontSize: 13)),
              ExcludeSemantics(
                child: Container(
                  constraints: const BoxConstraints(minWidth: 48),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: surfaceColor,
                    border: Border.all(color: const Color(0xFF4A4A4A)),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    _text(value),
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 12, fontFeatures: [FontFeature.tabularFigures()]),
                  ),
                ),
              ),
            ],
          ),
          GestureDetector(
            onDoubleTap: widget.enabled
                ? () {
                    setState(() => _dragging = null);
                    widget.onChangeEnd(reset);
                  }
                : null,
            child: Semantics(
              label: widget.label,
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  thumbShape: const _TriangleThumb(),
                  trackShape: const _ThinTrack(),
                ),
                child: Slider(
                  key: ValueKey('slider-${widget.label}'),
                  min: widget.min,
                  max: widget.max,
                  value: value,
                  semanticFormatterCallback: _text,
                  onChanged: widget.enabled
                      ? (v) {
                          setState(() => _dragging = v);
                          widget.onChanged(v);
                        }
                      : null,
                  onChangeEnd: (v) {
                    setState(() => _dragging = null);
                    widget.onChangeEnd(v);
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A small triangle under the track that points at the value.
class _TriangleThumb extends SliderComponentShape {
  const _TriangleThumb();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(14, 14);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final paint = Paint()..color = enableAnimation.value > 0.5 ? textColor : const Color(0xFF6A6A6A);
    final path = Path()
      ..moveTo(center.dx, center.dy + 2)
      ..lineTo(center.dx - 6, center.dy + 12)
      ..lineTo(center.dx + 6, center.dy + 12)
      ..close();
    context.canvas.drawPath(path, paint);
    // A short tick through the track so the exact position is easy to read.
    context.canvas.drawRect(Rect.fromCenter(center: center, width: 2, height: 8), paint);
  }
}

/// A plain 2 px gray track.
class _ThinTrack extends SliderTrackShape with BaseSliderTrackShape {
  const _ThinTrack();

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isEnabled = false,
    bool isDiscrete = false,
    required TextDirection textDirection,
  }) {
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    context.canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(1)),
      Paint()..color = const Color(0xFF6A6A6A),
    );
  }
}
