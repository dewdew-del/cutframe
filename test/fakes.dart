import 'dart:io';

import 'package:cutframe/engine/file_ops.dart';
import 'package:cutframe/models/clip.dart';
import 'package:cutframe/models/light_params.dart';
import 'package:cutframe/models/probe_info.dart';
import 'package:cutframe/player/playback.dart';
import 'package:flutter/foundation.dart';

/// A 1080p h264 clip on a fixed drive, 10 s unless [length] says otherwise.
Clip clipFor(String path, {Duration length = const Duration(seconds: 10), bool onFixedDrive = true}) => Clip(
  path: path,
  onFixedDrive: onFixedDrive,
  info: ProbeInfo(
    duration: length,
    width: 1920,
    height: 1080,
    codec: 'h264',
    sizeBytes: 10 * 1024 * 1024,
    fps: 30,
    isHdr: false,
    rotation: 0,
  ),
);

/// Records every call; [calls] reads like "open a.mp4", "setLight null".
class FakePlayback implements PlaybackControl {
  final calls = <String>[];
  @override
  final ValueNotifier<Duration> position = ValueNotifier(Duration.zero);
  @override
  final ValueNotifier<bool> playing = ValueNotifier(false);
  @override
  String? openPath;

  @override
  Future<void> open(String path) async {
    calls.add('open $path');
    openPath = path;
  }

  @override
  Future<void> release(String path) async {
    calls.add('release $path');
    if (openPath?.toLowerCase() == path.toLowerCase()) openPath = null;
  }

  @override
  Future<void> togglePlay() async {
    calls.add('togglePlay');
    playing.value = !playing.value;
  }

  @override
  Future<void> seek(Duration to) async {
    calls.add('seek ${to.inMilliseconds}');
    position.value = to;
  }

  @override
  Future<void> stepFrame(int direction) async => calls.add('stepFrame $direction');

  @override
  Future<void> setLight(LightParams? light) async =>
      calls.add('setLight ${light == null || light.isNeutral ? 'null' : light.toJson()}');

  @override
  Future<void> dispose() async => calls.add('dispose');
}

/// In-memory files. Set a `fail*` field to make that call throw.
class FakeFileOps implements FileOps {
  final calls = <String>[];
  final sizes = <String, int>{};
  bool fixedDrive = true;
  bool failRecycle = false, failRename = false;
  final times = FileTimes(DateTime(2026, 1, 1), DateTime(2026, 1, 2));

  @override
  Future<bool> isOnFixedDrive(String path) async {
    calls.add('isOnFixedDrive');
    return fixedDrive;
  }

  @override
  Future<FileTimes> readTimes(String path) async {
    calls.add('readTimes $path');
    return times;
  }

  @override
  Future<void> writeTimes(String path, FileTimes t) async => calls.add('writeTimes $path');

  @override
  Future<void> recycle(String path) async {
    calls.add('recycle $path');
    if (failRecycle) throw const FileSystemException('locked');
    sizes.remove(path);
  }

  @override
  Future<void> rename(String from, String to) async {
    calls.add('rename $from -> $to');
    if (failRename) throw const FileSystemException('rename');
    final s = sizes.remove(from);
    if (s != null) sizes[to] = s;
  }

  @override
  Future<void> deleteIfExists(String path) async {
    calls.add('delete $path');
    sizes.remove(path);
  }

  @override
  Future<int> sizeOf(String path) async => sizes[path] ?? 0;
}
