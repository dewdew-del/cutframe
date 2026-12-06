// Owner: Agent A (A4). Signatures are final; replace the bodies.
import 'file_ops.dart';

/// Real file operations through Win32 (Recycle Bin, file times, drive type).
class WinFileOps implements FileOps {
  const WinFileOps();

  @override
  Future<bool> isOnFixedDrive(String path) => throw UnimplementedError();
  @override
  Future<FileTimes> readTimes(String path) => throw UnimplementedError();
  @override
  Future<void> writeTimes(String path, FileTimes times) => throw UnimplementedError();
  @override
  Future<void> recycle(String path) => throw UnimplementedError();
  @override
  Future<void> rename(String from, String to) => throw UnimplementedError();
  @override
  Future<void> deleteIfExists(String path) => throw UnimplementedError();
  @override
  Future<int> sizeOf(String path) => throw UnimplementedError();
}
