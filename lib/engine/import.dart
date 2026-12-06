// Owner: Agent A (A2). Signatures are final; replace the bodies.
import '../models/clip.dart';
import '../models/probe_info.dart';

typedef ImportResult = ({List<Clip> clips, List<({String path, String reason})> skipped});

/// Expands folders (one level), drops temp files and duplicates (case-insensitive), probes 3 at a time.
Future<ImportResult> importPaths(
  List<String> paths, {
  required Set<String> existing,
  required Future<ProbeInfo> Function(String path) probe,
  required Future<bool> Function(String path) isOnFixedDrive,
}) => throw UnimplementedError();
