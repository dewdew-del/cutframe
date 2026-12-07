import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../engine/thumbnails.dart';
import '../models/clip.dart';
import '../session.dart';
import 'theme.dart';

const _tileExtent = 84.0;

/// Adapted from PressFrame's filmstrip: the bottom bar with clip tiles, the `12 / 33`
/// counter and the Next button. Only the tiles on screen exist.
class Filmstrip extends StatefulWidget {
  final Session session;
  final ThumbnailCache? thumbs; // null in widget tests: gray tiles
  final VoidCallback? onLast; // Next on the last clip opens Review; null keeps it disabled
  const Filmstrip({super.key, required this.session, this.thumbs, this.onLast});

  @override
  State<Filmstrip> createState() => _FilmstripState();
}

class _FilmstripState extends State<Filmstrip> {
  final _scroll = ScrollController();
  int _lastSelected = -1;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  // Keep the selected clip in view when the arrow keys walk off the edge.
  void _reveal(int index) {
    if (!_scroll.hasClients) return;
    final view = _scroll.position;
    final start = index * _tileExtent, end = start + _tileExtent;
    if (start < view.pixels) {
      _scroll.jumpTo(start);
    } else if (end > view.pixels + view.viewportDimension) {
      _scroll.jumpTo((end - view.viewportDimension).clamp(0.0, view.maxScrollExtent));
    }
  }

  @override
  Widget build(BuildContext context) => Container(
    color: panelColor,
    height: 72,
    child: ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) {
        final session = widget.session;
        final clips = session.clips;
        if (session.selectedIndex != _lastSelected) {
          _lastSelected = session.selectedIndex;
          WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(_lastSelected));
        }
        return Row(
          children: [
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                itemExtent: _tileExtent,
                itemCount: clips.length,
                itemBuilder: (context, i) => FilmstripTile(
                  // A new ProbeInfo (after Apply) means a new file, so a fresh poster.
                  key: ObjectKey(clips[i].info),
                  clip: clips[i],
                  selected: i == session.selectedIndex,
                  thumbs: widget.thumbs,
                  onTap: () => session.select(i),
                ),
              ),
            ),
            if (clips.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text('${session.selectedIndex + 1} / ${clips.length}'),
              ),
            if (session.selectedIndex < clips.length - 1)
              Tooltip(
                message: 'Next clip (Down)',
                child: FilledButton(onPressed: session.next, child: const Text('Next')),
              )
            else
              Tooltip(
                message: 'Go to Review',
                child: FilledButton(onPressed: widget.onLast, child: const Text('Next')),
              ),
            const SizedBox(width: 12),
          ],
        );
      },
    ),
  );
}

class FilmstripTile extends StatefulWidget {
  final Clip clip;
  final bool selected;
  final ThumbnailCache? thumbs;
  final VoidCallback onTap;

  const FilmstripTile({super.key, required this.clip, required this.selected, required this.onTap, this.thumbs});

  @override
  State<FilmstripTile> createState() => _FilmstripTileState();
}

class _FilmstripTileState extends State<FilmstripTile> {
  late final Future<File?>? _poster = widget.thumbs?.poster(widget.clip);

  @override
  Widget build(BuildContext context) {
    final clip = widget.clip;
    final name = p.basename(clip.path);
    return Semantics(
      label: 'Clip $name${clip.isTrimmed ? ', trimmed' : ''}${clip.isLightEdited ? ', light edited' : ''}',
      selected: widget.selected,
      button: true,
      child: Tooltip(
        message: name,
        waitDuration: const Duration(milliseconds: 600),
        child: InkWell(
          onTap: widget.onTap,
          child: Container(
            margin: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFF3A3A3A),
              border: Border.all(color: widget.selected ? accentColor : Colors.transparent, width: 2),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Poster(future: _poster),
                if (clip.isEdited)
                  Positioned(
                    left: 2,
                    bottom: 2,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: const Color(0xB0000000), borderRadius: BorderRadius.circular(3)),
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (clip.isTrimmed) const Icon(Icons.content_cut, size: 12, color: Colors.white),
                            if (clip.isLightEdited) const Icon(Icons.wb_sunny, size: 12, color: Colors.white),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A poster frame once it's ready; nothing (the gray tile shows) until then or on failure.
class Poster extends StatelessWidget {
  final Future<File?>? future;
  const Poster({super.key, required this.future});

  @override
  Widget build(BuildContext context) => FutureBuilder<File?>(
    future: future,
    builder: (context, snap) {
      final file = snap.data;
      if (file == null) return const SizedBox.shrink();
      return Image.file(file, fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: (_, _, _) => const SizedBox.shrink());
    },
  );
}
