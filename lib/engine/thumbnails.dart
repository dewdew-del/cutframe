import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/clip.dart';
import 'pool.dart';
import 'tools.dart';

/// 64-bit FNV-1a as 16 hex chars. Stable across runs, unlike Object.hash.
String _fnv1a64(String s) {
  var h = 0xcbf29ce484222325;
  for (final b in utf8.encode(s)) {
    h = (h ^ b) * 0x100000001b3; // wraps at 64 bits
  }
  String hex(int v) => v.toRadixString(16).padLeft(8, '0');
  return hex(h >>> 32) + hex(h & 0xffffffff);
}

/// Frame grabs cached on disk, at most [workers] ffmpeg processes at once.
class ThumbnailCache {
  final FfTools _tools;
  final String dir;
  final Pool _pool;
  final _tokens = <String, Set<CancelToken>>{}; // by lower-case path
  final _inFlight = <String, Future<File?>>{}; // same request twice shares one process

  ThumbnailCache(FfTools tools, {required this.dir, int workers = 2}) : _tools = tools, _pool = Pool(workers);

  /// One frame, 96 px high. null on failure or cancel.
  Future<File?> poster(Clip clip) {
    final at = (clip.info.duration.inMicroseconds * 0.1 / 1e6).toStringAsFixed(3);
    return _get(clip, '-poster', (out) => ['-ss', at, '-i', clip.path, '-frames:v', '1', '-vf', 'scale=-2:96', out]);
  }

  /// [count] frames side by side in one image, 72 px high. null on failure or cancel.
  Future<File?> strip(Clip clip, {int count = 12}) {
    final secs = clip.info.duration.inMicroseconds / 1e6;
    final vf = 'fps=$count/${(secs > 0 ? secs : 1).toStringAsFixed(3)},scale=-2:72,tile=${count}x1';
    return _get(clip, '-strip$count', (out) => ['-i', clip.path, '-vf', vf, '-frames:v', '1', out]);
  }

  void cancel(String path) {
    for (final t in _tokens.remove(path.toLowerCase()) ?? <CancelToken>{}) {
      t.cancel();
    }
  }

  Future<File?> _get(Clip clip, String suffix, List<String> Function(String out) args) {
    final lower = clip.path.toLowerCase();
    final request = '$lower|$suffix';
    final running = _inFlight[request];
    if (running != null) return running;
    // Registered before any await, so cancel() right after this call still wins.
    final token = CancelToken();
    (_tokens[lower] ??= {}).add(token);
    return _inFlight[request] = _make(clip.path, lower, suffix, args, token)
        .catchError((Object _) => null)
        .whenComplete(() {
          _inFlight.remove(request);
          _tokens[lower]?.remove(token);
        });
  }

  Future<File?> _make(
    String path,
    String lower,
    String suffix,
    List<String> Function(String out) args,
    CancelToken token,
  ) async {
    final stat = await File(path).stat();
    if (stat.type != FileSystemEntityType.file) return null;
    final base = p.join(dir, '${_fnv1a64('$lower|${stat.size}|${stat.modified.microsecondsSinceEpoch}')}$suffix');
    final out = File('$base.jpg');
    if (await out.exists()) return out;

    return _pool.run(() async {
      if (token.isCancelled) return null;
      // Written under another name first, so a killed run never leaves a broken cached image.
      final part = File('$base.part.jpg');
      try {
        await Directory(dir).create(recursive: true);
        final r = await _tools.run(
          _tools.ffmpeg,
          ['-hide_banner', '-nostdin', '-y', '-v', 'error', ...args(part.path)],
          timeout: const Duration(seconds: 60),
          cancel: token,
        );
        if (token.isCancelled || r.exitCode != 0 || !await part.exists()) return null;
        return await part.rename(out.path);
      } catch (_) {
        return null;
      } finally {
        if (await part.exists()) await part.delete();
      }
    });
  }
}
