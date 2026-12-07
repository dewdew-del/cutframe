import 'dart:convert';
import 'dart:io';

import '../models/probe_info.dart';
import 'tools.dart';

class ProbeFailure implements Exception {
  final String reason; // plain sentence shown to the user
  const ProbeFailure(this.reason);
  @override
  String toString() => 'ProbeFailure: $reason';
}

const _unreadable = 'This file could not be opened.';
const _stillCodecs = {'mjpeg', 'png', 'bmp', 'webp', 'gif', 'tiff', 'jpegxl', 'heif', 'av1_image'};

Duration _seconds(Object? v) {
  final s = double.tryParse('${v ?? ''}');
  return s == null || !s.isFinite ? Duration.zero : Duration(microseconds: (s * 1e6).round());
}

double _rate(Object? v) {
  final parts = '${v ?? ''}'.split('/');
  final n = double.tryParse(parts.first), d = parts.length > 1 ? double.tryParse(parts[1]) : 1.0;
  return n == null || d == null || d == 0 ? 0 : n / d;
}

/// ffprobe `-show_format -show_streams` JSON → ProbeInfo. Throws [ProbeFailure].
ProbeInfo parseProbeJson(String json, int sizeBytes) {
  final Map<String, dynamic> root;
  try {
    root = jsonDecode(json) as Map<String, dynamic>;
  } catch (_) {
    throw const ProbeFailure(_unreadable);
  }
  final streams = (root['streams'] as List? ?? []).cast<Map<String, dynamic>>();
  final format = root['format'] as Map<String, dynamic>? ?? {};
  final video = streams
      .where((s) => s['codec_type'] == 'video' && (s['disposition'] as Map?)?['attached_pic'] != 1)
      .firstOrNull;
  if (video == null) throw const ProbeFailure('No video in this file.');

  var duration = _seconds(format['duration']);
  if (duration == Duration.zero) duration = _seconds(video['duration']);
  final codec = '${video['codec_name'] ?? ''}';
  final formatName = '${format['format_name'] ?? ''}';
  if (duration < const Duration(milliseconds: 500)) {
    final still = _stillCodecs.contains(codec) || formatName.startsWith('image2') || formatName.endsWith('_pipe');
    throw ProbeFailure(still ? 'This is a picture, not a video.' : 'This clip is shorter than half a second.');
  }

  num? rotation;
  for (final d in (video['side_data_list'] as List? ?? []).cast<Map<String, dynamic>>()) {
    if (d['rotation'] is num) rotation = d['rotation'] as num;
  }
  rotation ??= num.tryParse('${(video['tags'] as Map?)?['rotate'] ?? ''}') ?? 0;

  final transfer = video['color_transfer'];
  final fps = _rate(video['avg_frame_rate']);
  return ProbeInfo(
    duration: duration,
    width: (video['width'] as num?)?.toInt() ?? 0,
    height: (video['height'] as num?)?.toInt() ?? 0,
    codec: codec,
    sizeBytes: sizeBytes,
    fps: fps > 0 ? fps : _rate(video['r_frame_rate']),
    isHdr: transfer == 'arib-std-b67' || transfer == 'smpte2084',
    rotation: (rotation.round() % 360 + 360) % 360,
  );
}

/// ffprobe packet CSV (`pts_time,flags`) → sorted keyframe times.
List<Duration> parseKeyframeCsv(String csv) {
  final out = <Duration>[];
  for (final line in const LineSplitter().convert(csv)) {
    final cols = line.split(',');
    final t = double.tryParse(cols.first);
    if (cols.length > 1 && cols[1].contains('K') && t != null) out.add(Duration(microseconds: (t * 1e6).round()));
  }
  return out..sort();
}

Future<ProbeInfo> probe(FfTools tools, String path) async {
  final RunResult r;
  try {
    r = await tools.run(tools.ffprobe, [
      '-v', 'error', '-print_format', 'json', '-show_format', '-show_streams', path, //
    ], timeout: const Duration(seconds: 30));
  } on ProcessTimeout {
    throw const ProbeFailure(_unreadable);
  }
  if (r.exitCode != 0) throw const ProbeFailure(_unreadable);
  return parseProbeJson(r.stdout, await File(path).length());
}

/// Reads packet flags only (no decoding), so it is fast even on long clips.
Future<List<Duration>> readKeyframes(FfTools tools, String path, {CancelToken? cancel}) async {
  final r = await tools.run(
    tools.ffprobe,
    [
      '-v', 'error', '-select_streams', 'v:0', '-show_entries', 'packet=pts_time,flags', '-of', 'csv=p=0', path, //
    ],
    timeout: const Duration(minutes: 2),
    cancel: cancel,
  );
  if (r.exitCode != 0 || (cancel?.isCancelled ?? false)) {
    throw const ProbeFailure('Could not read the keyframes of this clip.');
  }
  return parseKeyframeCsv(r.stdout);
}
