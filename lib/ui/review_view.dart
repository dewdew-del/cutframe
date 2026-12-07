import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../engine/thumbnails.dart';
import '../models/clip.dart';
import '../session.dart';
import 'filmstrip.dart' show Poster;
import 'theme.dart';
import 'time_format.dart';

typedef BatchCounts = ({int apply, int reencode, int untouched, int blocked});

/// What Apply will do: edited clips on a fixed drive get applied; edited clips elsewhere are blocked.
BatchCounts countBatch(List<Clip> clips) {
  var apply = 0, reencode = 0, untouched = 0, blocked = 0;
  for (final c in clips) {
    if (!c.isEdited) {
      untouched++;
    } else if (!c.onFixedDrive) {
      blocked++;
    } else {
      apply++;
      if (c.needsReencode) reencode++;
    }
  }
  return (apply: apply, reencode: reencode, untouched: untouched, blocked: blocked);
}

/// Every clip in a grid with old → new length and what Apply will do with it.
class ReviewView extends StatelessWidget {
  final Session session;
  final ThumbnailCache? thumbs;
  final VoidCallback onOpenInEdit;
  final VoidCallback? onApply; // null: nothing to apply, or Apply is running

  const ReviewView({super.key, required this.session, required this.onOpenInEdit, this.thumbs, this.onApply});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final clips = session.clips;
      final n = countBatch(clips);
      final summary = [
        '${n.apply} to apply',
        '${n.reencode} re-encode',
        '${n.untouched} untouched',
        if (n.blocked > 0) "${n.blocked} can't apply",
      ].join(' · ');
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Row(
              children: [
                Expanded(child: Text(summary, style: const TextStyle(fontWeight: FontWeight.w600))),
                FilledButton(onPressed: onApply, child: const Text('Apply')),
              ],
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(12),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 240,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 0.8,
              ),
              itemCount: clips.length,
              itemBuilder: (context, i) => ReviewTile(
                key: ObjectKey(clips[i].info),
                clip: clips[i],
                selected: i == session.selectedIndex,
                thumbs: thumbs,
                onTap: () {
                  session.select(i);
                  onOpenInEdit();
                },
              ),
            ),
          ),
        ],
      );
    },
  );
}

class ReviewTile extends StatefulWidget {
  final Clip clip;
  final bool selected;
  final ThumbnailCache? thumbs;
  final VoidCallback onTap;

  const ReviewTile({super.key, required this.clip, required this.selected, required this.onTap, this.thumbs});

  @override
  State<ReviewTile> createState() => _ReviewTileState();
}

class _ReviewTileState extends State<ReviewTile> {
  late final _poster = widget.thumbs?.poster(widget.clip);

  @override
  Widget build(BuildContext context) {
    final c = widget.clip;
    final tags = [
      if (c.needsReencode) 're-encode',
      if (c.info.isHdr && c.isLightEdited) 'HDR: light edit may change colours',
      if (!c.onFixedDrive && c.isEdited) "Can't apply: no Recycle Bin on this drive",
      if (!c.isEdited) 'skipped',
    ];
    return Opacity(
      opacity: c.isEdited ? 1 : 0.45,
      child: Material(
        color: panelColor,
        child: InkWell(
          onTap: widget.onTap,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              border: Border.all(color: widget.selected ? accentColor : Colors.transparent, width: 2),
            ),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AspectRatio(
                    aspectRatio: 16 / 9,
                    child: ColoredBox(color: const Color(0xFF3A3A3A), child: Poster(future: _poster)),
                  ),
                  const SizedBox(height: 6),
                  Text(p.basename(c.path), maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(
                    c.isTrimmed
                        ? '${formatTime(c.info.duration, decimals: 1)} → ${formatTime(c.newLength, decimals: 1)}'
                        : formatTime(c.info.duration, decimals: 1),
                    style: TextStyle(fontSize: 12, color: hintColor, fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                  const SizedBox(height: 4),
                  Wrap(spacing: 4, runSpacing: 4, children: [for (final t in tags) _Tag(t)]),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  const _Tag(this.text);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(border: Border.all(color: hintColor), borderRadius: BorderRadius.circular(4)),
    child: Text(text, style: const TextStyle(fontSize: 11)),
  );
}
