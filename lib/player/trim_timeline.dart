import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../engine/thumbnails.dart';
import '../engine/trim.dart';
import '../models/clip.dart';
import '../session.dart';
import '../ui/theme.dart';
import 'playback.dart';

/// Thumbnail strip with start/end handles, dimmed cut-off areas and the playhead.
class TrimTimeline extends StatelessWidget {
  final Session session;
  final PlaybackControl playback;
  final ThumbnailCache? thumbs; // null in widget tests: gray bar
  const TrimTimeline({super.key, required this.session, required this.playback, this.thumbs});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 72,
    child: ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final c = session.selected;
        if (c == null || c.info.duration <= Duration.zero) {
          return ColoredBox(color: Theme.of(context).dividerColor);
        }
        return _Timeline(key: ValueKey(c.path.toLowerCase()), clip: c, session: session, playback: playback, thumbs: thumbs);
      },
    ),
  );
}

enum _Target { start, end, scrub }

class _Timeline extends StatefulWidget {
  final Clip clip;
  final Session session;
  final PlaybackControl playback;
  final ThumbnailCache? thumbs;
  const _Timeline({super.key, required this.clip, required this.session, required this.playback, this.thumbs});

  @override
  State<_Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<_Timeline> {
  static const _handle = 12.0, _grab = 24.0; // grab: half of a 48 px hit area

  _Target? _target;
  Duration? _drag; // handle time while dragging; committed to the session on release (one undo entry)

  Clip get _c => widget.clip;
  Duration get _len => _c.info.duration;

  Duration _timeAt(double x, double w) => _len * (x / w).clamp(0.0, 1.0);
  double _xOf(Duration t, double w) => w * t.inMicroseconds / _len.inMicroseconds;

  /// Where the handles show now, including an uncommitted drag. Snaps like Session.setTrimStart.
  ({Duration start, Duration end}) _shown() {
    final d = _drag;
    if (d == null) return (start: _c.trimStart, end: _c.end);
    if (_target == _Target.end) return (start: _c.trimStart, end: clampTrim(_c.trimStart, d, _len).end);
    final kfs = _c.keyframes!;
    final r = clampTrim(snapStart(d, kfs), _c.end, _len);
    return (start: snapStart(r.start, kfs), end: r.end);
  }

  void _dragStart(double x, double w) {
    final s = _shown(), xs = _xOf(s.start, w), xe = _xOf(s.end, w);
    final ds = (x - xs).abs(), de = (x - xe).abs();
    final nearStart = ds <= _grab, nearEnd = de <= _grab;
    if (nearEnd && (!nearStart || de < ds || (de == ds && x >= xe))) {
      _target = _Target.end;
    } else if (nearStart) {
      // keyframes not loaded yet: the start can't snap, so it can't move
      _target = _c.keyframes == null ? null : _Target.start;
    } else {
      _target = _Target.scrub;
      widget.playback.seek(_timeAt(x, w));
    }
  }

  void _dragUpdate(double x, double w) {
    final t = _timeAt(x, w);
    switch (_target) {
      case _Target.start || _Target.end:
        setState(() => _drag = t);
        final s = _shown();
        widget.playback.seek(_target == _Target.start ? s.start : s.end); // show the frame the cut lands on
      case _Target.scrub:
        widget.playback.seek(t);
      case null:
    }
  }

  void _dragEnd() {
    final d = _drag;
    if (d != null && _target == _Target.start) widget.session.setTrimStart(d);
    if (d != null && _target == _Target.end) widget.session.setTrimEnd(d);
    setState(() {
      _target = null;
      _drag = null;
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final w = box.maxWidth;
      final s = _shown(), xs = _xOf(s.start, w), xe = _xOf(s.end, w);
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down, // pick the handle under the press, not where the slop ended
        onTapUp: (d) => widget.playback.seek(_timeAt(d.localPosition.dx, w)),
        onHorizontalDragStart: (d) => _dragStart(d.localPosition.dx, w),
        onHorizontalDragUpdate: (d) => _dragUpdate(d.localPosition.dx, w),
        onHorizontalDragEnd: (_) => _dragEnd(),
        onHorizontalDragCancel: _dragEnd,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Stack(
            children: [
              Positioned.fill(child: _Strip(clip: _c, thumbs: widget.thumbs)),
              Positioned(left: 0, width: xs, top: 0, bottom: 0, child: const ColoredBox(color: Color(0x99000000))),
              Positioned(left: xe, right: 0, top: 0, bottom: 0, child: const ColoredBox(color: Color(0x99000000))),
              _handleAt(
                left: xs,
                tooltip: 'Drag to set the start (I). Snaps to a keyframe.',
                loading: _c.keyframes == null,
              ),
              _handleAt(left: xe - _handle, tooltip: 'Drag to set the end (O)'),
              ValueListenableBuilder<Duration>(
                valueListenable: widget.playback.position,
                builder: (context, pos, _) => Positioned(
                  left: (_xOf(pos, w) - 1).clamp(0.0, w - 2),
                  width: 2,
                  top: 0,
                  bottom: 0,
                  child: IgnorePointer(child: ColoredBox(color: accentColor)),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  /// A 12 px accent bar with a 48 px hover area. Drags are handled by the parent detector.
  Widget _handleAt({required double left, required String tooltip, bool loading = false}) => Positioned(
    left: left + _handle / 2 - _grab,
    width: _grab * 2,
    top: 0,
    bottom: 0,
    child: Tooltip(
      message: loading ? 'Finding keyframes…' : tooltip,
      triggerMode: TooltipTriggerMode.manual,
      child: MouseRegion(
        cursor: loading ? SystemMouseCursors.wait : SystemMouseCursors.resizeLeftRight,
        child: Center(
          child: Container(
            width: _handle,
            decoration: BoxDecoration(color: accentColor, borderRadius: BorderRadius.circular(3)),
            alignment: Alignment.center,
            child: loading
                ? const SizedBox.square(
                    dimension: 8,
                    child: CircularProgressIndicator(strokeWidth: 1.5, color: Color(0xFF0B1A2B)),
                  )
                : Container(width: 2, height: 20, color: const Color(0xFF0B1A2B)),
          ),
        ),
      ),
    ),
  );
}

/// The clip's thumbnail strip, or a gray bar. Asks the cache once per clip file, not on every rebuild.
class _Strip extends StatefulWidget {
  final Clip clip;
  final ThumbnailCache? thumbs;
  const _Strip({required this.clip, required this.thumbs});

  @override
  State<_Strip> createState() => _StripState();
}

class _StripState extends State<_Strip> {
  Future<File?>? _file;

  @override
  void initState() {
    super.initState();
    _file = widget.thumbs?.strip(widget.clip);
  }

  @override
  void didUpdateWidget(_Strip old) {
    super.didUpdateWidget(old);
    // a new path, or new info after Apply rewrote the file
    if (old.clip.path != widget.clip.path || !identical(old.clip.info, widget.clip.info) || old.thumbs != widget.thumbs) {
      _file = widget.thumbs?.strip(widget.clip);
    }
  }

  @override
  Widget build(BuildContext context) {
    final gray = ColoredBox(color: Theme.of(context).dividerColor);
    return FutureBuilder<File?>(
      future: _file,
      builder: (context, snap) {
        final f = snap.data;
        return f == null ? gray : Image.file(f, fit: BoxFit.fill, gaplessPlayback: true);
      },
    );
  }
}
