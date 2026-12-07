import 'package:cutframe/models/light_params.dart';
import 'package:cutframe/session.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

Duration s(num v) => Duration(microseconds: (v * 1e6).round());

void main() {
  test('duplicate paths with different casing are kept once', () {
    final session = Session()..addClips([clipFor(r'C:\a.MP4')]);
    session.addClips([clipFor(r'c:\A.mp4'), clipFor(r'c:\b.mp4')]);
    expect(session.clips.length, 2);
  });

  test('trim start snaps to a keyframe, trim end at the clip end stores null', () {
    final session = Session()..addClips([clipFor('a.mp4')]);
    session.setKeyframes('a.mp4', [s(0), s(2), s(4)]);
    session.setTrimStart(s(2.5));
    expect(session.selected!.trimStart, s(2));
    session.setTrimEnd(s(5));
    expect(session.selected!.trimEnd, s(5));
    session.setTrimEnd(s(10));
    expect(session.selected!.trimEnd, isNull);
  });

  test('a slider drag is one undo step and shows live', () {
    final session = Session()..addClips([clipFor('a.mp4')]);
    session.dragLight(const LightParams(brightness: 0.2));
    session.dragLight(const LightParams(brightness: 0.4));
    expect(session.liveLight.value, const LightParams(brightness: 0.4));
    session.commitLight(const LightParams(brightness: 0.4));
    expect(session.liveLight.value, isNull);
    expect(session.canUndo, isTrue);
    session.undo();
    expect(session.selected!.light, LightParams.neutral);
    expect(session.canUndo, isFalse);
    session.redo();
    expect(session.selected!.light, const LightParams(brightness: 0.4));
  });

  test('undo keeps keyframes loaded after the edit', () {
    final session = Session()..addClips([clipFor('a.mp4')]);
    session.commitLight(const LightParams(contrast: 0.5));
    session.setKeyframes('a.mp4', [s(0)]);
    session.undo();
    expect(session.selected!.keyframes, [s(0)]);
  });

  test('history is per clip', () {
    final session = Session()..addClips([clipFor('a.mp4'), clipFor('b.mp4')]);
    session.commitLight(const LightParams(contrast: 0.5));
    session.next();
    expect(session.canUndo, isFalse);
    session.previous();
    expect(session.canUndo, isTrue);
  });

  test('removing the last selected clip selects the one before', () {
    final session = Session()..addClips([clipFor('a.mp4'), clipFor('b.mp4')]);
    session.select(1);
    session.remove(1);
    expect(session.selectedIndex, 0);
    expect(session.clips.length, 1);
  });

  test('markApplied resets the edit and history', () {
    final session = Session()..addClips([clipFor('a.mp4')]);
    session.setKeyframes('a.mp4', [s(0)]);
    session.commitLight(const LightParams(brightness: 1));
    session.markApplied('a.mp4', clipFor('a.mp4', length: s(4)).info);
    expect(session.selected!.isEdited, isFalse);
    expect(session.selected!.info.duration, s(4));
    expect(session.selected!.keyframes, isNull);
    expect(session.canUndo, isFalse);
  });

  test('reset is undoable', () {
    final session = Session()..addClips([clipFor('a.mp4')]);
    session.commitLight(const LightParams(brightness: 1));
    session.resetSelected();
    expect(session.selected!.isEdited, isFalse);
    session.undo();
    expect(session.selected!.light.brightness, 1);
  });

  test('start does not move until keyframes are known', () {
    final session = Session()..addClips([clipFor('a.mp4')]);
    session.setTrimStart(s(3));
    expect(session.selected!.trimStart, Duration.zero);
    expect(session.canUndo, isFalse);
    session.setKeyframes('a.mp4', const []); // keyframes could not be read
    session.setTrimStart(s(3));
    expect(session.selected!.trimStart, Duration.zero);
  });
}
