import 'dart:io';

import 'package:cutframe/engine/import.dart';
import 'package:cutframe/engine/probe.dart';
import 'package:cutframe/models/probe_info.dart';
import 'package:flutter_test/flutter_test.dart';

ProbeInfo info([int seconds = 10]) => ProbeInfo(
  duration: Duration(seconds: seconds),
  width: 1920,
  height: 1080,
  codec: 'h264',
  sizeBytes: 1,
  fps: 30,
  isHdr: false,
  rotation: 0,
);

Future<ProbeInfo> okProbe(String path) async => info();
Future<bool> fixed(String path) async => true;

void main() {
  test('the same file with different casing is kept once', () async {
    final r = await importPaths(
      [r'C:\a.MP4', r'c:\A.mp4', r'C:\b.mp4'],
      existing: {r'C:\B.MP4'},
      probe: okProbe,
      isOnFixedDrive: fixed,
    );
    expect(r.clips.map((c) => c.path), [r'C:\a.MP4']);
    expect(r.skipped, isEmpty);
  });

  test('our own temp files are ignored', () async {
    final probed = <String>[];
    final r = await importPaths(
      [r'D:\v\.clip.cutframe.tmp.mp4', r'D:\v\clip.mp4'],
      existing: {},
      probe: (p) async {
        probed.add(p);
        return info();
      },
      isOnFixedDrive: fixed,
    );
    expect(r.clips.map((c) => c.path), [r'D:\v\clip.mp4']);
    expect(probed, [r'D:\v\clip.mp4']);
  });

  test("a name with ñ and an apostrophe imports", () async {
    final r = await importPaths([r"D:\v\Clip ñ 'one'.mp4"], existing: {}, probe: okProbe, isOnFixedDrive: fixed);
    expect(r.clips.single.path, r"D:\v\Clip ñ 'one'.mp4");
  });

  test('unreadable files are skipped with a plain reason', () async {
    final r = await importPaths(
      [r'D:\v\song.m4a', r'D:\v\broken.mp4', r'D:\v\ok.mp4'],
      existing: {},
      probe: (p) async {
        if (p.endsWith('song.m4a')) throw const ProbeFailure('No video in this file.');
        if (p.endsWith('broken.mp4')) throw StateError('boom');
        return info();
      },
      isOnFixedDrive: fixed,
    );
    expect(r.clips.map((c) => c.path), [r'D:\v\ok.mp4']);
    expect(r.skipped, [
      (path: r'D:\v\song.m4a', reason: 'No video in this file.'),
      (path: r'D:\v\broken.mp4', reason: 'This file could not be opened.'),
    ]);
  });

  test('order is kept when probes finish out of order, at most 3 at once', () async {
    var running = 0, peak = 0;
    final paths = [for (var i = 0; i < 6; i++) 'D:\\v\\$i.mp4'];
    final r = await importPaths(
      paths,
      existing: {},
      probe: (p) async {
        running++;
        if (running > peak) peak = running;
        // later files finish first
        await Future<void>.delayed(Duration(milliseconds: 60 - 10 * paths.indexOf(p)));
        running--;
        return info(paths.indexOf(p) + 1);
      },
      isOnFixedDrive: fixed,
    );
    expect(r.clips.map((c) => c.path), paths);
    expect(r.clips.map((c) => c.info.duration.inSeconds), [1, 2, 3, 4, 5, 6]);
    expect(peak, 3);
  });

  test('onFixedDrive comes from the callback', () async {
    final r = await importPaths(
      [r'C:\a.mp4', r'E:\b.mp4'],
      existing: {},
      probe: okProbe,
      isOnFixedDrive: (p) async => p.startsWith('C:'),
    );
    expect(r.clips.map((c) => c.onFixedDrive), [true, false]);
  });

  test('a folder goes one level deep, sorted by name', () async {
    final dir = await Directory.systemTemp.createTemp('cutframe_import_');
    addTearDown(() => dir.delete(recursive: true));
    for (final n in ['b.mp4', 'A.mp4', '.c.cutframe.tmp.mp4']) {
      File('${dir.path}/$n').writeAsStringSync('x');
    }
    Directory('${dir.path}/sub').createSync();
    File('${dir.path}/sub/deep.mp4').writeAsStringSync('x');

    final r = await importPaths([dir.path], existing: {}, probe: okProbe, isOnFixedDrive: fixed);
    expect(r.clips.map((c) => c.path.split(Platform.pathSeparator).last), ['A.mp4', 'b.mp4']);
  });
}
