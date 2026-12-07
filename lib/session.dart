import 'package:flutter/foundation.dart';

import 'engine/trim.dart';
import 'models/clip.dart';
import 'models/light_params.dart';
import 'models/probe_info.dart';

/// All state for the current batch. The only place clips change.
///
/// [addListener] hears committed changes; [liveLight] carries slider values during a drag,
/// so only the preview updates while dragging.
class Session extends ChangeNotifier {
  final List<Clip> _clips = [];
  int _selected = 0;
  // Undo history per clip (keyed by lowercased path): edits before each change.
  final Map<String, List<ClipEdit>> _undo = {}, _redo = {};

  final ValueNotifier<LightParams?> _live = ValueNotifier(null);
  ValueListenable<LightParams?> get liveLight => _live;

  /// True while the user holds Before.
  final ValueNotifier<bool> showBefore = ValueNotifier(false);

  List<Clip> get clips => List.unmodifiable(_clips);
  int get selectedIndex => _selected;
  Clip? get selected => _clips.isEmpty ? null : _clips[_selected];

  static String _key(String path) => path.toLowerCase();

  int _indexOf(String path) {
    final k = _key(path);
    return _clips.indexWhere((c) => _key(c.path) == k);
  }

  /// True while Apply writes files; keyboard edits are ignored meanwhile.
  final ValueNotifier<bool> busy = ValueNotifier(false);

  void addClips(List<Clip> clips) {
    final seen = {for (final c in _clips) _key(c.path)};
    final fresh = [for (final c in clips) if (seen.add(_key(c.path))) c];
    if (fresh.isEmpty) return;
    _clips.addAll(fresh);
    notifyListeners();
  }

  void setKeyframes(String path, List<Duration> keyframes) {
    final i = _indexOf(path);
    if (i < 0) return;
    _clips[i] = _clips[i].copyWith(keyframes: keyframes);
    notifyListeners();
  }

  void select(int index) {
    if (index < 0 || index >= _clips.length || index == _selected) return;
    _endDrag();
    _selected = index;
    notifyListeners();
  }

  void next() => select(_selected + 1);
  void previous() => select(_selected - 1);

  /// Records the current edit for undo, then applies [edit] to the selected clip.
  void _change(ClipEdit Function(Clip c) edit) {
    final c = selected;
    if (c == null) return;
    final after = edit(c);
    if (after == c.edit) return;
    (_undo[_key(c.path)] ??= []).add(c.edit);
    _redo.remove(_key(c.path));
    _clips[_selected] = c.withEdit(after);
    notifyListeners();
  }

  /// Does nothing until keyframes are known: an unsnapped start would cut somewhere else than shown.
  void setTrimStart(Duration t) => _change((c) {
    final kfs = c.keyframes;
    if (kfs == null) return c.edit;
    final r = clampTrim(snapStart(t, kfs), c.end, c.info.duration);
    // clamping may push start past a keyframe; snap again, never later than requested
    return (trimStart: snapStart(r.start, kfs), trimEnd: _endOrNull(r.end, c), light: c.light);
  });

  void setTrimEnd(Duration t) => _change((c) {
    final r = clampTrim(c.trimStart, t, c.info.duration);
    return (trimStart: c.trimStart, trimEnd: _endOrNull(r.end, c), light: c.light);
  });

  static Duration? _endOrNull(Duration end, Clip c) => end >= c.info.duration ? null : end;

  void dragLight(LightParams p) => _live.value = p;

  void commitLight(LightParams p) {
    _live.value = null;
    _change((c) => (trimStart: c.trimStart, trimEnd: c.trimEnd, light: p));
  }

  void _endDrag() => _live.value = null;

  void resetSelected() =>
      _change((c) => (trimStart: Duration.zero, trimEnd: null, light: LightParams.neutral));

  bool get canUndo => selected != null && (_undo[_key(selected!.path)]?.isNotEmpty ?? false);
  bool get canRedo => selected != null && (_redo[_key(selected!.path)]?.isNotEmpty ?? false);

  void undo() => _step(_undo, _redo);
  void redo() => _step(_redo, _undo);

  void _step(Map<String, List<ClipEdit>> from, Map<String, List<ClipEdit>> to) {
    final c = selected;
    if (c == null) return;
    final stack = from[_key(c.path)];
    if (stack == null || stack.isEmpty) return;
    _endDrag();
    (to[_key(c.path)] ??= []).add(c.edit);
    _clips[_selected] = c.withEdit(stack.removeLast());
    notifyListeners();
  }

  /// Takes a clip out of the batch. The file on disk is not touched.
  void remove(int index) {
    if (index < 0 || index >= _clips.length) return;
    _endDrag();
    final k = _key(_clips.removeAt(index).path);
    _undo.remove(k);
    _redo.remove(k);
    if (_selected > index || _selected >= _clips.length) _selected = _selected > 0 ? _selected - 1 : 0;
    notifyListeners();
  }

  /// After Apply wrote the edit into the file: new file info, no edit, no history, keyframes reloaded later.
  void markApplied(String path, ProbeInfo info) {
    final i = _indexOf(path);
    if (i < 0) return;
    final old = _clips[i];
    _clips[i] = Clip(path: old.path, info: info, onFixedDrive: old.onFixedDrive);
    _undo.remove(_key(path));
    _redo.remove(_key(path));
    notifyListeners();
  }
}
