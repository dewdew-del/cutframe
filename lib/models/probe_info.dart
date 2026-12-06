/// What ffprobe told us about a clip.
class ProbeInfo {
  final Duration duration;
  final int width, height;
  final String codec; // e.g. "h264"
  final int sizeBytes;
  final double fps;
  final bool isHdr;
  final int rotation; // degrees, 0/90/180/270

  const ProbeInfo({
    required this.duration,
    required this.width,
    required this.height,
    required this.codec,
    required this.sizeBytes,
    required this.fps,
    required this.isHdr,
    required this.rotation,
  });
}
