// Owner: Agent B (B2). Constructor is final; replace the body.
import 'package:flutter/material.dart';

import '../session.dart';
import 'playback.dart';

/// Video, transport controls and the floating toolbar for the selected clip.
class PlayerView extends StatefulWidget {
  final Session session;
  final PlaybackControl playback;
  const PlayerView({super.key, required this.session, required this.playback});

  @override
  State<PlayerView> createState() => _PlayerViewState();
}

class _PlayerViewState extends State<PlayerView> {
  @override
  Widget build(BuildContext context) => const Placeholder();
}
