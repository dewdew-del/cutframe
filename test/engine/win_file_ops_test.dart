@TestOn('windows')
library;

import 'dart:io';

import 'package:cutframe/engine/file_ops.dart';
import 'package:cutframe/engine/win_file_ops.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const ops = WinFileOps();
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('cutframe_winops_'));
  tearDown(() => dir.delete(recursive: true));

  File make(String name, [List<int> bytes = const [1]]) =>
      File('${dir.path}${Platform.pathSeparator}$name')..writeAsBytesSync(bytes);

  test('the temp folder is on a fixed drive', () async {
    expect(await ops.isOnFixedDrive(make('a.mp4').path), true);
  });

  test("times round-trip on a name with ñ and an apostrophe", () async {
    final f = make("Clip ñ 'one'.mp4");
    final t = FileTimes(DateTime(2020, 5, 6, 7, 8, 9), DateTime(2021, 2, 3, 4, 5, 6));
    await ops.writeTimes(f.path, t);
    final back = await ops.readTimes(f.path);
    expect(back.created.difference(t.created).inSeconds, 0);
    expect(back.modified.difference(t.modified).inSeconds, 0);
    expect(f.lastModifiedSync().difference(t.modified).inSeconds, 0);
  });

  test("rename, size and delete on a name with ñ and an apostrophe", () async {
    final f = make("Clip ñ 'one'.mp4", [1, 2, 3]);
    final to = '${dir.path}${Platform.pathSeparator}Clip ñ \'two\'.mp4';
    await ops.rename(f.path, to);
    expect(f.existsSync(), false);
    expect(await ops.sizeOf(to), 3);
    await ops.deleteIfExists(to);
    await ops.deleteIfExists(to); // already gone: no error
    expect(await ops.sizeOf(to), 0);
  });

  test('reading times of a missing file throws', () async {
    expect(ops.readTimes('${dir.path}/missing.mp4'), throwsA(isA<FileSystemException>()));
  });

  test('recycle moves a 1-byte temp file away', () async {
    final f = make('cutframe recycle test ñ.bin');
    await ops.recycle(f.path);
    expect(f.existsSync(), false);
  });
}
