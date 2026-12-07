import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../models/light_params.dart';
import '../player/playback.dart';
import '../session.dart';
import 'labeled_slider.dart';
import 'theme.dart';
import 'time_format.dart';

/// The 300 px right panel: Trim, Light and File info, each collapsible like PressFrame's.
class EditPanel extends StatelessWidget {
  final Session session;
  final PlaybackControl playback;
  const EditPanel({super.key, required this.session, required this.playback});

  @override
  Widget build(BuildContext context) => Material(
    color: panelColor,
    child: SingleChildScrollView(
      child: Column(
        children: [
          _section('Trim', TrimSection(session: session, playback: playback)),
          _section('Light', LightSection(session: session)),
          _section('File info', FileInfoSection(session: session)),
        ],
      ),
    ),
  );

  Widget _section(String title, Widget child) => ExpansionTile(
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
    initiallyExpanded: true,
    maintainState: true,
    children: [child],
  );
}

class TrimSection extends StatelessWidget {
  final Session session;
  final PlaybackControl playback;
  const TrimSection({super.key, required this.session, required this.playback});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final clip = session.selected;
      final on = clip != null;
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TimeBox(
                    key: const ValueKey('trim-start'),
                    label: 'Start',
                    value: clip?.trimStart ?? Duration.zero,
                    enabled: on,
                    onCommit: (t) {
                      session.setTrimStart(t);
                      return session.selected!.trimStart;
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TimeBox(
                    key: const ValueKey('trim-end'),
                    label: 'End',
                    value: clip?.end ?? Duration.zero,
                    enabled: on,
                    onCommit: (t) {
                      session.setTrimEnd(t);
                      return session.selected!.end;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Tooltip(
                    message: 'Start the clip at the playhead (I)',
                    child: OutlinedButton(
                      onPressed: on ? () => session.setTrimStart(playback.position.value) : null,
                      child: const Text('Set start here'),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Tooltip(
                    message: 'End the clip at the playhead (O)',
                    child: OutlinedButton(
                      onPressed: on ? () => session.setTrimEnd(playback.position.value) : null,
                      child: const Text('Set end here'),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Length ${formatTime(clip?.newLength ?? Duration.zero)}',
              style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
            ),
            if (on) ...[
              const SizedBox(height: 4),
              Text(
                switch (clip.keyframes) {
                  null => 'Finding keyframes…',
                  [] => "Couldn't read this clip's keyframes, so its start can't be moved.",
                  _ => 'Start moves back to the nearest keyframe, so the cut is clean.',
                },
                style: TextStyle(fontSize: 12, color: hintColor),
              ),
            ],
          ],
        ),
      );
    },
  );
}

/// A `m:ss.mmm` box. Commits on Enter or when focus leaves; bad input goes back to [value].
class TimeBox extends StatefulWidget {
  final String label;
  final Duration value;
  final bool enabled;

  /// Gets the typed time, returns the time actually stored (after snapping and clamping).
  final Duration Function(Duration) onCommit;

  const TimeBox({
    super.key,
    required this.label,
    required this.value,
    required this.onCommit,
    this.enabled = true,
  });

  @override
  State<TimeBox> createState() => _TimeBoxState();
}

class _TimeBoxState extends State<TimeBox> {
  late final _text = TextEditingController(text: formatTime(widget.value));
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(TimeBox old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus) _text.text = formatTime(widget.value);
  }

  void _commit() {
    final t = parseTime(_text.text);
    final shown = formatTime(widget.value);
    if (t == null || _text.text.trim() == shown) {
      _text.text = shown;
      return;
    }
    _text.text = formatTime(widget.onCommit(t));
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _text,
    focusNode: _focus,
    enabled: widget.enabled,
    onSubmitted: (_) => _commit(),
    style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
    decoration: InputDecoration(labelText: widget.label, isDense: true, border: const OutlineInputBorder()),
  );
}

typedef _LightSlider = (String, double Function(LightParams), LightParams Function(LightParams, double));

final List<_LightSlider> _lightSliders = [
  ('Brightness', (l) => l.brightness, (l, v) => l.copyWith(brightness: v)),
  ('Contrast', (l) => l.contrast, (l, v) => l.copyWith(contrast: v)),
  ('Shadows', (l) => l.shadows, (l, v) => l.copyWith(shadows: v)),
  ('Highlights', (l) => l.highlights, (l, v) => l.copyWith(highlights: v)),
  ('Whites', (l) => l.whites, (l, v) => l.copyWith(whites: v)),
  ('Blacks', (l) => l.blacks, (l, v) => l.copyWith(blacks: v)),
];

String _hundred(double v) {
  final n = (v * 100).round();
  return '${n > 0 ? '+' : ''}$n';
}

class LightSection extends StatelessWidget {
  final Session session;
  const LightSection({super.key, required this.session});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final clip = session.selected;
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (label, get, set) in _lightSliders)
              LabeledSlider(
                label: label,
                min: -1,
                max: 1,
                value: clip == null ? 0 : get(clip.light),
                enabled: clip != null,
                format: _hundred,
                // Read the light fresh each time: the drag updates it without rebuilding us.
                onChanged: (v) => session.dragLight(set(session.selected!.light, v)),
                onChangeEnd: (v) => session.commitLight(set(session.selected!.light, v)),
              ),
          ],
        ),
      );
    },
  );
}

class FileInfoSection extends StatelessWidget {
  final Session session;
  const FileInfoSection({super.key, required this.session});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final clip = session.selected;
      if (clip == null) return const SizedBox.shrink();
      final info = clip.info;
      final rows = {
        'Name': p.basename(clip.path),
        'Length': formatTime(info.duration),
        'Resolution': '${info.width} × ${info.height}',
        'Size': '${(info.sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB',
        'Codec': info.codec,
        if (info.isHdr) 'HDR': 'Yes',
      };
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Column(
          children: [
            for (final e in rows.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 84, child: Text(e.key, style: TextStyle(fontSize: 13, color: hintColor))),
                    Expanded(child: Text(e.value, style: const TextStyle(fontSize: 13))),
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );
}
