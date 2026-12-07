import 'package:path/path.dart' as p;

import '../models/clip.dart';
import 'filters.dart';

/// `D:\v\My clip.MP4` → `D:\v\.My clip.cutframe.tmp.MP4`
String tempPathFor(String path) =>
    p.join(p.dirname(path), '.${p.basenameWithoutExtension(path)}.cutframe.tmp${p.extension(path)}');

/// False for containers that can't hold H.264 (.webm, .ogv, .ogg).
bool canHoldH264(String path) => !const {'.webm', '.ogv', '.ogg'}.contains(p.extension(path).toLowerCase());

String _secs(Duration d) => (d.inMicroseconds / 1e6).toStringAsFixed(6);

/// ffmpeg arguments that write [clip]'s edit to [outPath].
List<String> buildArgs(Clip clip, String outPath) => [
  '-hide_banner', '-nostdin', '-y', '-progress', 'pipe:1', '-nostats', //
  '-ss', _secs(clip.trimStart), '-i', clip.path,
  // Data tracks (Canon/iPhone timecode, GoPro telemetry) can't be copied into a new MP4;
  // the muxer rebuilds the timecode track from the metadata tag.
  '-map', '0', '-map', '-0:d?', '-map_metadata', '0', '-ignore_unknown',
  '-t', _secs(clip.newLength), '-c', 'copy',
  if (clip.needsReencode) ...[
    '-filter:v:0', outputChain(clip.light), '-c:v:0', 'libx264', '-crf', '18', '-preset', 'medium', //
  ] else ...[
    '-avoid_negative_ts',
    'make_zero',
  ],
  if (const {'.mp4', '.mov', '.m4v'}.contains(p.extension(clip.path).toLowerCase())) ...['-movflags', '+faststart'],
  outPath,
];

/// `out_time_us=1500000` → 1.5 s; anything else → null.
Duration? parseProgressLine(String line) {
  if (!line.startsWith('out_time_us=')) return null;
  final us = int.tryParse(line.substring('out_time_us='.length).trim());
  return us == null ? null : Duration(microseconds: us);
}
