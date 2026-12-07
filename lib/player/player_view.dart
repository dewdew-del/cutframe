import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../models/light_params.dart';
import '../session.dart';
import '../ui/theme.dart';
import 'mpv_playback.dart';
import 'playback.dart';

/// `m:ss.mmm`
String _fmt(Duration d) {
  final ms = d.inMilliseconds;
  return '${ms ~/ 60000}:${(ms ~/ 1000 % 60).toString().padLeft(2, '0')}.${(ms % 1000).toString().padLeft(3, '0')}';
}

/// Video, transport controls and the floating toolbar for the selected clip.
class PlayerView extends StatefulWidget {
  final Session session;
  final PlaybackControl playback;
  const PlayerView({super.key, required this.session, required this.playback});

  @override
  State<PlayerView> createState() => _PlayerViewState();
}

class _PlayerViewState extends State<PlayerView> {
  Session get _s => widget.session;
  String? _path;
  LightParams? _light;
  bool _lightSent = false, _lightQueued = false;

  @override
  void initState() {
    super.initState();
    _s.addListener(_sync);
    _s.liveLight.addListener(_sync);
    _s.showBefore.addListener(_sync);
    _sync();
  }

  @override
  void dispose() {
    _s.removeListener(_sync);
    _s.liveLight.removeListener(_sync);
    _s.showBefore.removeListener(_sync);
    super.dispose();
  }

  /// Opens the selected clip when it changes and schedules a light push.
  void _sync() {
    final c = _s.selected;
    if (c?.path != _path) {
      final old = _path;
      _path = c?.path;
      if (_path != null) {
        widget.playback.open(_path!).ignore(); // a file mpv cannot play just shows black
      } else if (old != null) {
        widget.playback.release(old).ignore();
      }
    }
    // commitLight clears liveLight before the clip gets the new light; batching avoids a one-frame flash.
    if (_lightQueued) return;
    _lightQueued = true;
    scheduleMicrotask(_pushLight);
  }

  /// Sends the light the preview should show, only when it changed.
  void _pushLight() {
    _lightQueued = false;
    if (!mounted) return;
    final c = _s.selected;
    var light = c == null || _s.showBefore.value ? null : (_s.liveLight.value ?? c.light);
    if (light != null && light.isNeutral) light = null;
    if (_lightSent && light == _light) return;
    _light = light;
    _lightSent = true;
    widget.playback.setLight(light).ignore();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.playback;
    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: p is MpvPlayback
                    ? Video(controller: p.video, controls: null, fill: Colors.black)
                    : const ColoredBox(color: Colors.black),
              ),
              Positioned(top: 8, right: 8, child: _toolbar()),
            ],
          ),
        ),
        _transport(),
      ],
    );
  }

  /// Floating pill over the video, like PressFrame's photo toolbar. Dark even in the light theme.
  Widget _toolbar() => Theme(
    data: cutFrameDarkTheme,
    child: ListenableBuilder(
      listenable: _s,
      builder: (context, _) {
        final has = _s.selected != null;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _BeforeButton(session: _s, enabled: has),
            const SizedBox(width: 8),
            Material(
              color: const Color(0xCC2A2A2A),
              shape: const StadiumBorder(),
              clipBehavior: Clip.antiAlias,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Undo (Ctrl+Z)',
                    onPressed: _s.canUndo ? _s.undo : null,
                    icon: const Icon(Icons.undo, size: 20),
                  ),
                  IconButton(
                    tooltip: 'Redo (Ctrl+Y)',
                    onPressed: _s.canRedo ? _s.redo : null,
                    icon: const Icon(Icons.redo, size: 20),
                  ),
                  IconButton(
                    tooltip: 'Reset trim and light for this clip',
                    onPressed: has && _s.selected!.isEdited ? _s.resetSelected : null,
                    icon: const Icon(Icons.restart_alt, size: 20),
                  ),
                  IconButton(
                    tooltip: 'Remove from batch (file is kept)',
                    onPressed: has ? () => _s.remove(_s.selectedIndex) : null,
                    icon: const Icon(Icons.delete_outline, size: 20),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );

  /// Frame back, play/pause, frame forward and the time. Only the small parts rebuild on ticks.
  Widget _transport() {
    final p = widget.playback;
    return Container(
      color: panelColor,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: ListenableBuilder(
        listenable: _s,
        builder: (context, _) {
          final c = _s.selected;
          final on = c != null;
          return Row(
            children: [
              IconButton(
                tooltip: 'Previous frame (←)',
                onPressed: on ? () => p.stepFrame(-1) : null,
                icon: const Icon(Icons.skip_previous),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: p.playing,
                builder: (context, playing, _) => IconButton(
                  tooltip: playing ? 'Pause (Space)' : 'Play (Space)',
                  onPressed: on ? p.togglePlay : null,
                  icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                ),
              ),
              IconButton(
                tooltip: 'Next frame (→)',
                onPressed: on ? () => p.stepFrame(1) : null,
                icon: const Icon(Icons.skip_next),
              ),
              const SizedBox(width: 8),
              if (c != null)
                ValueListenableBuilder<Duration>(
                  valueListenable: p.position,
                  builder: (context, pos, _) => Text(
                    '${_fmt(pos)} / ${_fmt(c.info.duration)}',
                    style: TextStyle(color: textColor, fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Press and hold to see the clip without its light edit; let go to see the edit again.
class _BeforeButton extends StatelessWidget {
  final Session session;
  final bool enabled;
  const _BeforeButton({required this.session, required this.enabled});

  void _set(bool v) => session.showBefore.value = enabled && v;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: session.showBefore,
    builder: (context, before, _) => Tooltip(
      message: 'Hold to see the clip before light edits',
      child: Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: FilledButton.tonal(
          // The hold is handled by the Listener; a no-op keeps the button looking enabled.
          onPressed: enabled ? () {} : null,
          style: FilledButton.styleFrom(
            backgroundColor: before ? accentColor : const Color(0xCC2A2A2A),
            foregroundColor: before ? const Color(0xFF0B1A2B) : const Color(0xFFE6E6E6),
          ),
          child: const Text('Before / After'),
        ),
      ),
    ),
  );
}
