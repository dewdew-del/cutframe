// Owner: Agent A (A1). Signatures are final; replace the bodies.
import '../models/probe_info.dart';
import 'tools.dart';

class ProbeFailure implements Exception {
  final String reason; // plain sentence shown to the user
  const ProbeFailure(this.reason);
  @override
  String toString() => 'ProbeFailure: $reason';
}

/// ffprobe `-show_format -show_streams` JSON → ProbeInfo. Throws [ProbeFailure].
ProbeInfo parseProbeJson(String json, int sizeBytes) => throw UnimplementedError();

/// ffprobe packet CSV (`pts_time,flags`) → sorted keyframe times.
List<Duration> parseKeyframeCsv(String csv) => throw UnimplementedError();

Future<ProbeInfo> probe(FfTools tools, String path) => throw UnimplementedError();

Future<List<Duration>> readKeyframes(FfTools tools, String path, {CancelToken? cancel}) =>
    throw UnimplementedError();
