import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../engine/import.dart';
import '../player/player_view.dart';
import '../player/trim_timeline.dart';
import '../session.dart';
import 'app_services.dart';
import 'apply_view.dart';
import 'filmstrip.dart';
import 'panels.dart';
import 'review_view.dart';
import 'theme.dart';

enum _Step { edit, review, apply }

/// Picks files (or one folder) to import. Returns no paths when cancelled.
typedef PathPicker = Future<List<String>> Function({required bool folder});

Future<List<String>> _filePicker({required bool folder}) async {
  if (folder) {
    final dir = await FilePicker.pickDirectory(dialogTitle: 'Choose a folder of clips');
    return [?dir?.toFilePath(windows: true)];
  }
  // Any file: whatever ffmpeg can open is allowed, and import skips the rest with a reason.
  final files = await FilePicker.pickFiles(dialogTitle: 'Choose clips');
  return [for (final f in files) ?f.path];
}

/// Laptop layout copied from PressFrame: top bar with the three steps, the player with a
/// 300 px panel on the right, and the filmstrip at the bottom.
class CutFrameShell extends StatefulWidget {
  final Session session;
  final AppServices services;
  final PathPicker pickPaths; // tests pass a fake
  const CutFrameShell({super.key, required this.session, required this.services, this.pickPaths = _filePicker});

  @override
  State<CutFrameShell> createState() => _CutFrameShellState();
}

class _CutFrameShellState extends State<CutFrameShell> {
  Session get session => widget.session;
  AppServices get services => widget.services;
  _Step _step = _Step.edit;
  bool _running = false; // Apply is writing files
  bool _importing = false;
  bool _dropping = false; // files are being dragged over the window
  int _applyRun = 0; // a new ApplyView for each Apply

  /// Small dark note near the top, so it doesn't cover the timeline or filmstrip.
  void _say(String message) {
    final size = MediaQuery.sizeOf(context);
    final side = ((size.width - 440) / 2).clamp(16.0, double.infinity);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFE6E6E6))),
          backgroundColor: const Color(0xF02A2A2A),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          margin: EdgeInsets.only(left: side, right: side, bottom: (size.height - 120).clamp(0.0, double.infinity)),
        ),
      );
  }

  Future<void> _pickAndImport({required bool folder}) async => _import(await widget.pickPaths(folder: folder));

  Future<void> _import(List<String> paths) async {
    if (paths.isEmpty || _running) return;
    setState(() => _importing = true);
    final ImportResult result;
    try {
      result = await services.importPaths(paths);
    } on Object {
      if (mounted) {
        setState(() => _importing = false);
        _say('Those files could not be added.');
      }
      return;
    }
    if (!mounted) return;
    setState(() => _importing = false);
    session.addClips(result.clips);
    for (final c in result.clips) {
      // No keyframes ([]) means the start can't move: snapStart always gives 0, so no wrong cut is possible.
      services.keyframes(c.path).then(
        (k) => session.setKeyframes(c.path, k),
        onError: (Object _) => session.setKeyframes(c.path, const []),
      ).ignore();
    }
    if (result.skipped.isNotEmpty) {
      await _showSkipped(result.skipped);
    } else if (result.clips.isEmpty) {
      _say('No new clips were found.');
    }
  }

  Future<void> _showSkipped(List<({String path, String reason})> skipped) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('These files were not added'),
      content: SizedBox(
        width: 460,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final s in skipped)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.basename(s.path), style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(s.reason),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
    ),
  );

  Future<void> _startApply() async {
    final count = countBatch(session.clips).apply;
    if (count == 0 || _running || !await confirmApply(context, count) || !mounted) return;
    setState(() {
      _step = _Step.apply;
      _running = true;
      session.busy.value = true;
      _applyRun++;
    });
  }

  Future<void> _deleteSelected() async {
    final c = session.selected;
    if (c == null || _running) return;
    final name = p.basename(c.path);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete $name?'),
        content: const Text('The file goes to the Recycle Bin. You can restore it from there.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await services.recycle(c.path);
    } on Object {
      if (!mounted) return;
      if (session.selected?.path == c.path) services.playback.open(c.path).ignore(); // recycle released it
      _say("Couldn't delete $name. It may be open in another app.");
      return;
    }
    if (!mounted) return;
    final i = session.clips.indexWhere((x) => x.path == c.path);
    if (i >= 0) session.remove(i);
    _say('$name was moved to the Recycle Bin.');
  }

  Future<void> _clearBatch() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear the batch?'),
        content: const Text('Edits that are not applied will be lost. Your files are not changed.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Clear')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    while (session.clips.isNotEmpty) {
      session.remove(session.clips.length - 1);
    }
    setState(() => _step = _Step.edit);
  }

  static const _shortcuts = {
    'Space': 'Play / pause',
    'I': 'Set the start at the playhead',
    'O': 'Set the end at the playhead',
    'Left / Right': 'Step one frame',
    'Up / Down': 'Previous / next clip',
    'Ctrl+Z': 'Undo',
    'Ctrl+Y': 'Redo',
    'Double-click a slider': 'Reset it',
    'Tab': 'Move between controls',
    'F1': 'This list',
  };

  void _help() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Keyboard shortcuts'),
      content: SizedBox(
        width: 460,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final e in _shortcuts.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    SizedBox(width: 200, child: Text(e.key, style: const TextStyle(fontWeight: FontWeight.w600))),
                    Expanded(child: Text(e.value)),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
    ),
  );

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.f1) {
      _help();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => DropTarget(
    enable: !_running,
    onDragEntered: (_) => setState(() => _dropping = true),
    onDragExited: (_) => setState(() => _dropping = false),
    onDragDone: (d) {
      setState(() => _dropping = false);
      _import([for (final f in d.files) f.path]);
    },
    child: Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        body: Column(
          children: [
            _topBar(),
            if (_importing) const LinearProgressIndicator(minHeight: 1) else const Divider(height: 1),
            Expanded(child: _body()),
            if (_step != _Step.apply)
              ListenableBuilder(
                listenable: session,
                builder: (context, _) => session.clips.isEmpty
                    ? const SizedBox.shrink()
                    : Column(
                        children: [
                          const Divider(height: 1),
                          Filmstrip(
                            session: session,
                            thumbs: services.thumbs,
                            onLast: _step == _Step.edit && !_running ? () => setState(() => _step = _Step.review) : null,
                          ),
                        ],
                      ),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _body() {
    if (_step == _Step.apply) {
      return ApplyView(
        key: ValueKey(_applyRun),
        session: session,
        services: services,
        onFinished: () => setState(() {
          _running = false;
          session.busy.value = false;
        }),
        onDone: () => setState(() => _step = _Step.edit),
      );
    }
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(border: Border.all(color: _dropping ? accentColor : Colors.transparent, width: 3)),
        child: session.clips.isEmpty
            ? _EmptyState(onImport: () => _pickAndImport(folder: false))
            : _step == _Step.review
            ? ReviewView(
                session: session,
                thumbs: services.thumbs,
                onOpenInEdit: () => setState(() => _step = _Step.edit),
                onApply: countBatch(session.clips).apply > 0 ? _startApply : null,
              )
            : _editor(),
      ),
    );
  }

  Widget _editor() => Row(
    children: [
      Expanded(
        child: Column(
          children: [
            Expanded(child: PlayerView(session: session, playback: services.playback, onDelete: _deleteSelected)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: SizedBox(
                height: 72,
                child: TrimTimeline(session: session, playback: services.playback, thumbs: services.thumbs),
              ),
            ),
          ],
        ),
      ),
      const VerticalDivider(width: 1),
      SizedBox(width: 300, child: EditPanel(session: session, playback: services.playback)),
    ],
  );

  Widget _topBar() => Container(
    color: panelColor,
    height: 48,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final any = session.clips.isNotEmpty;
        final canApply = countBatch(session.clips).apply > 0;
        final free = !_running;
        return Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(color: accentColor, borderRadius: BorderRadius.circular(6)),
              child: const Icon(Icons.content_cut, size: 18, color: Colors.white),
            ),
            const SizedBox(width: 8),
            const Text('CutFrame', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            const SizedBox(width: 16),
            PopupMenuButton<VoidCallback>(
              key: const ValueKey('import-menu'),
              tooltip: 'Import clips',
              enabled: free,
              onSelected: (run) => run(),
              itemBuilder: (context) => [
                PopupMenuItem(value: () => _pickAndImport(folder: false), child: const Text('Files…')),
                PopupMenuItem(value: () => _pickAndImport(folder: true), child: const Text('Folder…')),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                child: Text(
                  'Import ▾',
                  style: TextStyle(color: free ? accentColor : hintColor, fontWeight: FontWeight.w500),
                ),
              ),
            ),
            const Spacer(),
            _stepButton('1 Edit', _step == _Step.edit, free ? () => setState(() => _step = _Step.edit) : null),
            Text('›', style: TextStyle(color: hintColor)),
            _stepButton(
              '2 Review',
              _step == _Step.review,
              free && any ? () => setState(() => _step = _Step.review) : null,
            ),
            Text('›', style: TextStyle(color: hintColor)),
            _stepButton('3 Apply', _step == _Step.apply, free && canApply ? _startApply : null),
            const Spacer(),
            PopupMenuButton<VoidCallback>(
              tooltip: 'More',
              onSelected: (run) => run(),
              itemBuilder: (context) => [
                CheckedPopupMenuItem(
                  checked: lightThemeSetting.value,
                  value: () => lightThemeSetting.value = !lightThemeSetting.value,
                  child: const Text('Light theme'),
                ),
                PopupMenuItem(enabled: free && any, value: _clearBatch, child: const Text('Clear batch')),
              ],
              icon: const Icon(Icons.more_vert),
            ),
            IconButton(tooltip: 'Keyboard shortcuts (F1)', onPressed: _help, icon: const Icon(Icons.help_outline)),
          ],
        );
      },
    ),
  );

  // The current step is bold, so it reads without relying on color alone.
  Widget _stepButton(String label, bool active, VoidCallback? onPressed) => TextButton(
    onPressed: onPressed,
    child: Text(
      label,
      style: TextStyle(
        color: onPressed == null ? null : (active ? accentColor : textColor),
        fontWeight: active ? FontWeight.w700 : FontWeight.w400,
      ),
    ),
  );
}

/// The first screen: one big dashed drop zone.
class _EmptyState extends StatelessWidget {
  final VoidCallback onImport;
  const _EmptyState({required this.onImport});

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(48),
      child: CustomPaint(
        key: const ValueKey('drop-zone'),
        painter: _DashedBorder(hintColor),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 560, minHeight: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.video_library_outlined, size: 56, color: hintColor),
              const SizedBox(height: 16),
              const Text('Drop clips here or Import', style: TextStyle(fontSize: 18)),
              const SizedBox(height: 6),
              Text('Files or a whole folder. Your edits go back into the same files.', style: TextStyle(color: hintColor)),
              const SizedBox(height: 20),
              FilledButton(onPressed: onImport, child: const Text('Import clips')),
            ],
          ),
        ),
      ),
    ),
  );
}

class _DashedBorder extends CustomPainter {
  final Color color;
  const _DashedBorder(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final outline = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)));
    for (final metric in outline.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 14) {
        canvas.drawPath(metric.extractPath(d, d + 8), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => old.color != color;
}
