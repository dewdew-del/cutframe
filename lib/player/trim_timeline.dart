// Owner: Agent B (B3). Constructor is final; replace the body.
import 'package:flutter/material.dart';

import '../engine/thumbnails.dart';
import '../session.dart';
import 'playback.dart';

/// Thumbnail strip with start/end handles, dimmed cut-off areas and the playhead.
class TrimTimeline extends StatelessWidget {
  final Session session;
  final PlaybackControl playback;
  final ThumbnailCache? thumbs; // null in widget tests: gray bar
  const TrimTimeline({super.key, required this.session, required this.playback, this.thumbs});

  @override
  Widget build(BuildContext context) => const Placeholder();
}
