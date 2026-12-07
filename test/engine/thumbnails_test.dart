import 'dart:io';

import 'package:cutframe/engine/thumbnails.dart';
import 'package:cutframe/engine/tools.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../fakes.dart';

/// Real ffmpeg, but counts how many processes were started.
class CountingTools extends FfTools {
  int starts = 0;
  CountingTools() : super(FfTools.locate().ffmpeg, FfTools.locate().ffprobe);

  @override
  Future<RunResult> run(
    String exe,
    List<String> args, {
    Duration? timeout,
    void Function(String line)? onStdoutLine,
    CancelToken? cancel,
  }) {
    starts++;
    return super.run(exe, args, timeout: timeout, onStdoutLine: onStdoutLine, cancel: cancel);
  }
}

void main() {
  late Directory dir;
  late String clipPath;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('cutframe_thumbs_');
    clipPath = '${dir.path}${Platform.pathSeparator}Clip ñ \'one\'.mp4';
    final r = await Process.run('ffmpeg', [
      '-v', 'error', '-f', 'lavfi', '-i', 'testsrc2=size=640x360:rate=30', '-t', '2', //
      '-pix_fmt', 'yuv420p', clipPath,
    ]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
  });
  tearDownAll(() => dir.delete(recursive: true));

  test('strip is one image of 12 frames, 72 px high, then cached', () async {
    final tools = CountingTools();
    final cache = ThumbnailCache(tools, dir: '${dir.path}/cache1');
    final clip = clipFor(clipPath, length: const Duration(seconds: 2));

    final f = await cache.strip(clip);
    expect(f, isNotNull);
    final image = img.decodeJpg(f!.readAsBytesSync())!;
    expect(image.height, 72);
    expect(image.width, closeTo(12 * 72 * 16 / 9, 12 * 72 * 16 / 9 * 0.1));
    expect(tools.starts, 1);

    final again = await cache.strip(clip);
    expect(again!.path, f.path);
    expect(tools.starts, 1);
  });

  test('poster is one frame 96 px high', () async {
    final cache = ThumbnailCache(FfTools.locate(), dir: '${dir.path}/cache2');
    final f = await cache.poster(clipFor(clipPath, length: const Duration(seconds: 2)));
    final image = img.decodeJpg(f!.readAsBytesSync())!;
    expect((image.width, image.height), (170, 96));
  });

  test('cancel before the run gives null and starts nothing', () async {
    final tools = CountingTools();
    final cache = ThumbnailCache(tools, dir: '${dir.path}/cache3');
    final clip = clipFor(clipPath, length: const Duration(seconds: 2));
    final f = cache.strip(clip);
    cache.cancel(clipPath.toUpperCase());
    expect(await f, isNull);
    expect(tools.starts, 0);
    expect(await cache.strip(clip), isNotNull); // a later request still works
  });

  test('a missing file gives null', () async {
    final cache = ThumbnailCache(FfTools.locate(), dir: '${dir.path}/cache4');
    expect(await cache.poster(clipFor('${dir.path}/missing.mp4')), isNull);
  });
}
