// Owner: Agent A (A7). Signatures are final; replace the bodies.
import 'dart:io';

import '../models/clip.dart';
import 'tools.dart';

/// Frame grabs cached on disk, at most [workers] ffmpeg processes at once.
class ThumbnailCache {
  ThumbnailCache(FfTools tools, {required String dir, int workers = 2});

  /// One frame, 96 px high. null on failure or cancel.
  Future<File?> poster(Clip clip) => throw UnimplementedError();

  /// [count] frames side by side in one image, 72 px high. null on failure or cancel.
  Future<File?> strip(Clip clip, {int count = 12}) => throw UnimplementedError();

  void cancel(String path) => throw UnimplementedError();
}
