import 'dart:async';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../engine/apply_job.dart';
import '../engine/apply_queue.dart';
import '../models/clip.dart';
import '../session.dart';
import 'app_services.dart';
import 'theme.dart';

/// Asks before anything is written. true = go ahead.
Future<bool> confirmApply(BuildContext context, int count) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Apply edits to $count clip${count == 1 ? '' : 's'}?'),
        content: const Text('Originals will be moved to the Recycle Bin.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Apply')),
        ],
      ),
    ) ??
    false;

/// Runs Apply as soon as it's shown: one progress row per edited clip, then a summary.
class ApplyView extends StatefulWidget {
  final Session session;
  final AppServices services;
  final VoidCallback onFinished; // the run is over (the summary is showing)
  final VoidCallback onDone; // the user closed the summary

  const ApplyView({
    super.key,
    required this.session,
    required this.services,
    required this.onFinished,
    required this.onDone,
  });

  @override
  State<ApplyView> createState() => _ApplyViewState();
}

class _ApplyViewState extends State<ApplyView> {
  late final ApplyQueue _queue = widget.services.newQueue();
  late final List<Clip> _clips = widget.session.clips;
  late final _edited = [for (final c in _clips) if (c.isEdited) c];
  late final _rows = {for (final c in _edited) c.path.toLowerCase(): ValueNotifier<ApplyProgress?>(null)};
  StreamSubscription<ApplyProgress>? _sub;
  List<ApplyResult>? _results;
  final _dropped = <String>[]; // edited, but could not be read again afterwards
  bool _cancelling = false, _crashed = false;

  @override
  void initState() {
    super.initState();
    _sub = _queue.progress.listen((e) => _rows[e.path.toLowerCase()]?.value = e);
    _run();
  }

  Future<void> _run() async {
    var results = <ApplyResult>[];
    try {
      results = await _queue.run(_clips);
    } on Object {
      _crashed = true;
    }
    for (final r in results.where((r) => r.outcome == ApplyOutcome.edited)) {
      await _refresh(r.path);
    }
    if (!mounted) return;
    setState(() => _results = results);
    widget.onFinished();
  }

  /// The file on disk changed: read it again so a second Apply can't cut it twice.
  Future<void> _refresh(String path) async {
    final session = widget.session, services = widget.services;
    try {
      session.markApplied(path, await services.probe(path));
    } on Object {
      final i = session.clips.indexWhere((c) => c.path.toLowerCase() == path.toLowerCase());
      if (i >= 0) session.remove(i);
      _dropped.add(path);
      return;
    }
    services.keyframes(path).then((k) => session.setKeyframes(path, k), onError: (Object _) {}).ignore();
  }

  @override
  void dispose() {
    _sub?.cancel();
    for (final n in _rows.values) {
      n.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                results == null ? 'Applying edits. Keep CutFrame open.' : 'Apply finished',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.builder(
                  itemCount: _edited.length,
                  itemBuilder: (context, i) => _Row(
                    name: p.basename(_edited[i].path),
                    progress: _rows[_edited[i].path.toLowerCase()]!,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (results == null)
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton(
                    onPressed: _cancelling
                        ? null
                        : () {
                            _queue.cancel();
                            setState(() => _cancelling = true);
                          },
                    child: Text(_cancelling ? 'Stopping after the current clips…' : 'Cancel'),
                  ),
                )
              else
                _summary(results),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summary(List<ApplyResult> results) {
    int count(ApplyOutcome o) => results.where((r) => r.outcome == o).length;
    final failed = results.where((r) => r.outcome == ApplyOutcome.failed).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Edited ${count(ApplyOutcome.edited)} · Skipped ${count(ApplyOutcome.skipped)} · Failed ${count(ApplyOutcome.failed)}',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        for (final r in failed) Text('${p.basename(r.path)}: ${r.message ?? 'The edit failed.'}'),
        for (final path in _dropped)
          Text('${p.basename(path)} was edited but could not be read again, so it was taken out of the list.'),
        if (_crashed) const Text('Apply stopped because of an unexpected problem. Clips not listed as edited are unchanged.'),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(onPressed: widget.onDone, child: const Text('Done')),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  final String name;
  final ValueNotifier<ApplyProgress?> progress;
  const _Row({required this.name, required this.progress});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: ValueListenableBuilder<ApplyProgress?>(
      valueListenable: progress,
      builder: (context, e, _) {
        final r = e?.result;
        final failed = r?.outcome == ApplyOutcome.failed;
        final status = switch (r?.outcome) {
          null => e == null ? 'Waiting' : 'Working… ${(e.fraction * 100).round()}%',
          ApplyOutcome.edited => 'Done',
          ApplyOutcome.skipped => r!.message ?? 'Skipped',
          ApplyOutcome.failed => r!.message ?? 'The edit failed.',
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(name, overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    status,
                    textAlign: TextAlign.right,
                    style: TextStyle(fontSize: 12, color: failed ? Theme.of(context).colorScheme.error : hintColor),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            LinearProgressIndicator(
              value: r != null ? 1 : e?.fraction ?? 0,
              color: failed ? Theme.of(context).colorScheme.error : null,
            ),
          ],
        );
      },
    ),
  );
}
