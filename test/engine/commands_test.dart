import 'package:cutframe/engine/commands.dart';
import 'package:cutframe/engine/filters.dart';
import 'package:cutframe/models/light_params.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes.dart';

void main() {
  const light = LightParams(brightness: 0.4, shadows: 0.2);
  final trimmed = clipFor(r'D:\v\a.mp4').withEdit((
    trimStart: const Duration(milliseconds: 2002),
    trimEnd: const Duration(seconds: 8),
    light: LightParams.neutral,
  ));

  test('trim-only stream-copies in the design order', () {
    final args = buildArgs(trimmed, r'D:\v\.a.cutframe.tmp.mp4');
    expect(args.join(' '), contains('-c copy'));
    expect(args, isNot(contains('libx264')));
    expect(args, [
      '-hide_banner', '-nostdin', '-y', '-progress', 'pipe:1', '-nostats', //
      '-ss', '2.002000', '-i', r'D:\v\a.mp4',
      '-map', '0', '-map', '-0:d?', '-map_metadata', '0', '-ignore_unknown',
      '-t', '5.998000', '-c', 'copy', '-avoid_negative_ts', 'make_zero',
      '-movflags', '+faststart', r'D:\v\.a.cutframe.tmp.mp4',
    ]);
  });

  test('a light edit re-encodes only the first video stream', () {
    final clip = trimmed.withEdit((trimStart: trimmed.trimStart, trimEnd: trimmed.trimEnd, light: light));
    final joined = buildArgs(clip, 'out.mp4').join(' ');
    expect(joined, contains('-c copy -filter:v:0 ${outputChain(light)} -c:v:0 libx264 -crf 18 -preset medium'));
    expect(joined, isNot(contains('avoid_negative_ts')));
  });

  test('faststart only for mp4/mov/m4v', () {
    for (final ext in ['mp4', 'MOV', 'm4v']) {
      expect(buildArgs(clipFor('a.$ext'), 'o.$ext'), contains('-movflags'), reason: ext);
    }
    expect(buildArgs(clipFor('a.mkv'), 'o.mkv'), isNot(contains('-movflags')));
  });

  test('temp path sits next to the original', () {
    expect(tempPathFor(r'D:\v\My clip.MP4'), r'D:\v\.My clip.cutframe.tmp.MP4');
  });

  test('webm and ogg cannot hold H.264', () {
    expect(canHoldH264(r'D:\v\a.webm'), false);
    expect(canHoldH264(r'D:\v\a.OGV'), false);
    expect(canHoldH264(r'D:\v\a.ogg'), false);
    expect(canHoldH264(r'D:\v\a.mp4'), true);
    expect(canHoldH264(r'D:\v\a.mkv'), true);
  });

  test('progress lines', () {
    expect(parseProgressLine('out_time_us=1500000'), const Duration(milliseconds: 1500));
    expect(parseProgressLine('progress=end'), null);
    expect(parseProgressLine('out_time_us=N/A'), null);
  });
}
