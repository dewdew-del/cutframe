import 'light_params.dart';
import 'probe_info.dart';

/// The user-editable part of a clip; what undo/redo snapshots.
typedef ClipEdit = ({Duration trimStart, Duration? trimEnd, LightParams light});

/// One video in the batch with its trim and light edit. Immutable.
class Clip {
  final String path;
  final ProbeInfo info;
  final bool onFixedDrive; // false: no Recycle Bin on that drive, so Apply never touches it
  final List<Duration>? keyframes; // null until loaded
  final Duration trimStart;
  final Duration? trimEnd; // null = clip end
  final LightParams light;

  const Clip({
    required this.path,
    required this.info,
    required this.onFixedDrive,
    this.keyframes,
    this.trimStart = Duration.zero,
    this.trimEnd,
    this.light = LightParams.neutral,
  });

  Duration get end => trimEnd ?? info.duration;
  Duration get newLength => end - trimStart;
  bool get isTrimmed => trimStart > Duration.zero || trimEnd != null;
  bool get isLightEdited => !light.isNeutral;
  bool get isEdited => isTrimmed || isLightEdited;
  bool get needsReencode => isLightEdited;

  ClipEdit get edit => (trimStart: trimStart, trimEnd: trimEnd, light: light);

  Clip withEdit(ClipEdit e) => Clip(
    path: path,
    info: info,
    onFixedDrive: onFixedDrive,
    keyframes: keyframes,
    trimStart: e.trimStart,
    trimEnd: e.trimEnd,
    light: e.light,
  );

  Clip copyWith({List<Duration>? keyframes, ProbeInfo? info}) => Clip(
    path: path,
    info: info ?? this.info,
    onFixedDrive: onFixedDrive,
    keyframes: keyframes ?? this.keyframes,
    trimStart: trimStart,
    trimEnd: trimEnd,
    light: light,
  );
}
