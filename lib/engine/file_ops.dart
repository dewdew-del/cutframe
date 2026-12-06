class FileTimes {
  final DateTime created, modified;
  const FileTimes(this.created, this.modified);
}

/// The file-system calls the apply job makes. Real: `WinFileOps`; tests use a fake.
abstract interface class FileOps {
  /// False for USB sticks, SD cards and network drives: they have no Recycle Bin.
  Future<bool> isOnFixedDrive(String path);
  Future<FileTimes> readTimes(String path);
  Future<void> writeTimes(String path, FileTimes times);

  /// Moves [path] to the Recycle Bin. Throws FileSystemException on failure or abort.
  Future<void> recycle(String path);
  Future<void> rename(String from, String to);
  Future<void> deleteIfExists(String path);

  /// 0 when the file is missing.
  Future<int> sizeOf(String path);
}
