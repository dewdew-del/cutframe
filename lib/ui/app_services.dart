import '../engine/apply_queue.dart';
import '../engine/import.dart';
import '../engine/thumbnails.dart';
import '../models/probe_info.dart';
import '../player/playback.dart';

/// Everything the screens need from the engine and player; tests pass fakes.
class AppServices {
  final PlaybackControl playback;
  final ThumbnailCache? thumbs; // null in widget tests: gray tiles
  final Future<ImportResult> Function(List<String> paths) importPaths;
  final Future<List<Duration>> Function(String path) keyframes;
  final Future<ProbeInfo> Function(String path) probe;
  final ApplyQueue Function() newQueue;
  final Future<void> Function(String path) recycle; // throws if the file can't go to the Recycle Bin

  const AppServices({
    required this.playback,
    this.thumbs,
    required this.importPaths,
    required this.keyframes,
    required this.probe,
    required this.newQueue,
    required this.recycle,
  });
}
