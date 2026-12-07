import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../engine/filters.dart';
import '../models/light_params.dart';
import 'playback.dart';

/// The real player: one media_kit Player for the app's lifetime, light preview via mpv `vf`.
class MpvPlayback implements PlaybackControl {
  /// [logPath]: mpv warnings and errors are appended there (support logs); null = not kept.
  MpvPlayback({String? logPath}) {
    _subs = [
      if (logPath != null) _player.stream.log.listen((l) => _log(logPath, '${DateTime.now().toIso8601String()} ${l.level} ${l.prefix}: ${l.text}')),
      _player.stream.position.listen((p) => _position.value = p),
      _player.stream.playing.listen((p) => _playing.value = p),
    ];
    // Filters only run on decoded frames in system memory.
    _run(() => _mpv.setProperty('hwdec', 'auto-copy'));
  }

  final _player = Player(configuration: const PlayerConfiguration(logLevel: MPVLogLevel.warn));
  // The controller sets hwdec itself when created (default 'auto', which can keep frames on the GPU
  // where the light filters can't reach them), so it must be told 'auto-copy' too.
  late final VideoController video = VideoController(
    _player,
    configuration: const VideoControllerConfiguration(hwdec: 'auto-copy'),
  );
  NativePlayer get _mpv => _player.platform as NativePlayer;
  @visibleForTesting
  Player get debugPlayer => _player;

  final _position = ValueNotifier(Duration.zero);
  final _playing = ValueNotifier(false);
  late final List<StreamSubscription<Object>> _subs;
  String? _openPath;
  String _vf = '';
  Duration? _pendingSeek;

  // Every mpv call goes through this chain, so a fast clip switch can't open files out of order.
  Future<void> _queue = Future.value();
  Future<void> _run(Future<void> Function() f) {
    final next = _queue.then((_) => f());
    _queue = next.catchError((Object _) {});
    return next;
  }

  @override
  ValueListenable<Duration> get position => _position;
  @override
  ValueListenable<bool> get playing => _playing;
  @override
  String? get openPath => _openPath;

  @override
  Future<void> open(String path) {
    _openPath = path;
    return _run(() async {
      if (_openPath != path) return; // user already moved on to another clip
      _position.value = Duration.zero;
      // mpv drops seeks sent before the file is loaded; a known duration means it is.
      final loaded = _player.stream.duration.firstWhere((d) => d > Duration.zero);
      await _player.open(Media(path), play: false);
      await loaded.timeout(const Duration(seconds: 5), onTimeout: () => Duration.zero);
    });
  }

  @override
  Future<void> release(String path) {
    if (_openPath?.toLowerCase() != path.toLowerCase()) return _queue;
    _openPath = null;
    return _run(() async {
      await _player.stop();
      _position.value = Duration.zero;
    });
  }

  @override
  Future<void> togglePlay() => _run(_player.playOrPause);

  @override
  Future<void> seek(Duration to) {
    // Coalesce scrub seeks: a queued seek just takes the newest target.
    final alreadyQueued = _pendingSeek != null;
    _pendingSeek = to;
    if (alreadyQueued) return _queue;
    return _run(() async {
      final t = _pendingSeek!;
      _pendingSeek = null;
      await _player.seek(t);
    });
  }

  @override
  Future<void> stepFrame(int direction) => _run(() async {
    await _player.pause();
    await _mpv.command([direction < 0 ? 'frame-back-step' : 'frame-step']);
  });

  @override
  Future<void> setLight(LightParams? light) {
    final vf = mpvVf(light ?? LightParams.neutral);
    if (vf == _vf) return _queue;
    _vf = vf;
    return _run(() => _mpv.setProperty('vf', vf));
  }

  @override
  Future<void> dispose() async {
    for (final s in _subs) {
      await s.cancel();
    }
    await _queue;
    await _player.dispose();
    _position.dispose();
    _playing.dispose();
  }
}

void _log(String path, String line) {
  try {
    File(path)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('$line\n', mode: FileMode.append);
  } on FileSystemException {
    // logging must never break playback
  }
}
