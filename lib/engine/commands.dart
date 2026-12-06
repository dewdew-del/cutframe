// Owner: Agent A (A3). Signatures are final; replace the bodies.
import '../models/clip.dart';

/// `D:\v\My clip.MP4` → `D:\v\.My clip.cutframe.tmp.MP4`
String tempPathFor(String path) => throw UnimplementedError();

/// False for containers that can't hold H.264 (.webm, .ogv, .ogg).
bool canHoldH264(String path) => throw UnimplementedError();

/// ffmpeg arguments that write [clip]'s edit to [outPath].
List<String> buildArgs(Clip clip, String outPath) => throw UnimplementedError();

/// `out_time_us=1500000` → 1.5 s; anything else → null.
Duration? parseProgressLine(String line) => throw UnimplementedError();
