import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;
import 'package:win32/win32.dart';

import 'file_ops.dart';

/// Real file operations through Win32 (Recycle Bin, file times, drive type).
class WinFileOps implements FileOps {
  const WinFileOps();

  @override
  Future<bool> isOnFixedDrive(String path) async =>
      using((arena) => GetDriveType(arena.pcwstr(p.rootPrefix(p.absolute(path)))) == DRIVE_FIXED);

  /// Opens [path] for attribute access only, runs [body], and always closes the handle.
  T _withHandle<T>(String path, int access, T Function(HANDLE h, Arena arena) body) => using((arena) {
    final r = CreateFile(
      arena.pcwstr(path),
      access,
      FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
      null,
      OPEN_EXISTING,
      FILE_ATTRIBUTE_NORMAL,
      null,
    );
    if (!r.value.isValid) throw FileSystemException('Could not open the file', path, OSError('', r.error));
    try {
      return body(r.value, arena);
    } finally {
      r.value.close();
    }
  });

  @override
  Future<FileTimes> readTimes(String path) async => _withHandle(path, FILE_READ_ATTRIBUTES, (h, arena) {
    final info = arena<BY_HANDLE_FILE_INFORMATION>();
    final r = GetFileInformationByHandle(h, info);
    if (!r.value) throw FileSystemException('Could not read the file times', path, OSError('', r.error));
    return FileTimes(
      info.ref.ftCreationTime.toDateTime(isUtc: false),
      info.ref.ftLastWriteTime.toDateTime(isUtc: false),
    );
  });

  @override
  Future<void> writeTimes(String path, FileTimes times) async => _withHandle(path, FILE_WRITE_ATTRIBUTES, (h, arena) {
    final r = SetFileTime(
      h,
      times.created.toFILETIME(allocator: arena),
      null,
      times.modified.toFILETIME(allocator: arena),
    );
    if (!r.value) throw FileSystemException('Could not set the file times', path, OSError('', r.error));
  });

  @override
  Future<void> recycle(String path) async => using((arena) {
    final op = arena<SHFILEOPSTRUCT>()
      ..ref.wFunc = FO_DELETE
      // double-null-terminated list of one full path; FOF_ALLOWUNDO is what sends it to the Recycle Bin
      ..ref.pFrom = [p.absolute(path)].toPwstr(allocator: arena)
      // FOF_WANTNUKEWARNING: if the file can't go to the bin (too big, bin off), Windows must ask
      // instead of deleting it for good; a No aborts and the original stays.
      ..ref.fFlags = FOF_ALLOWUNDO | FOF_NOCONFIRMATION | FOF_WANTNUKEWARNING | FOF_SILENT | FOF_NOERRORUI;
    final r = SHFileOperation(op);
    if (r.value != 0 || op.ref.fAnyOperationsAborted) {
      throw FileSystemException('Could not move the file to the Recycle Bin', path, OSError('', r.value));
    }
  });

  @override
  Future<void> rename(String from, String to) => File(from).rename(to);

  @override
  Future<void> deleteIfExists(String path) async {
    try {
      await File(path).delete();
    } on PathNotFoundException {
      // already gone
    }
  }

  @override
  Future<int> sizeOf(String path) async {
    try {
      return await File(path).length();
    } on FileSystemException {
      return 0;
    }
  }
}
