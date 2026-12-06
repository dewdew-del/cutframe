// Owner: Agent B (B1). Signatures are final; replace the bodies.
import 'package:flutter/foundation.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../models/light_params.dart';
import 'playback.dart';

/// The real player: one media_kit Player for the app's lifetime, light preview via mpv `vf`.
class MpvPlayback implements PlaybackControl {
  MpvPlayback();

  VideoController get video => throw UnimplementedError();

  @override
  ValueListenable<Duration> get position => throw UnimplementedError();
  @override
  ValueListenable<bool> get playing => throw UnimplementedError();
  @override
  String? get openPath => throw UnimplementedError();
  @override
  Future<void> open(String path) => throw UnimplementedError();
  @override
  Future<void> release(String path) => throw UnimplementedError();
  @override
  Future<void> togglePlay() => throw UnimplementedError();
  @override
  Future<void> seek(Duration to) => throw UnimplementedError();
  @override
  Future<void> stepFrame(int direction) => throw UnimplementedError();
  @override
  Future<void> setLight(LightParams? light) => throw UnimplementedError();
  @override
  Future<void> dispose() => throw UnimplementedError();
}
