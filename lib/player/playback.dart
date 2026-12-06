import 'package:flutter/foundation.dart';

import '../models/light_params.dart';

/// What the UI needs from the video player. Real: `MpvPlayback`; tests use a fake.
abstract interface class PlaybackControl {
  ValueListenable<Duration> get position;
  ValueListenable<bool> get playing;
  String? get openPath;

  Future<void> open(String path);

  /// Closes the file if [path] is the one open, so Apply can replace it.
  Future<void> release(String path);
  Future<void> togglePlay();
  Future<void> seek(Duration to);

  /// -1 back, +1 forward; pauses first.
  Future<void> stepFrame(int direction);

  /// null or neutral = no filter.
  Future<void> setLight(LightParams? light);
  Future<void> dispose();
}
