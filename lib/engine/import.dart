import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/clip.dart';
import '../models/probe_info.dart';
import 'pool.dart';
import 'probe.dart';

typedef ImportResult = ({List<Clip> clips, List<({String path, String reason})> skipped});

final _tempName = RegExp(r'^\..*\.cutframe\.tmp\.');

/// Expands folders (one level), drops temp files and duplicates (case-insensitive), probes 3 at a time.
Future<ImportResult> importPaths(
  List<String> paths, {
  required Set<String> existing,
  required Future<ProbeInfo> Function(String path) probe,
  required Future<bool> Function(String path) isOnFixedDrive,
}) async {
  final skipped = <({String path, String reason})>[];
  final files = <String>[];
  for (final path in paths) {
    if (!FileSystemEntity.isDirectorySync(path)) {
      files.add(path);
      continue;
    }
    try {
      final inside = Directory(path).listSync().whereType<File>().map((f) => f.path).toList()
        ..sort((a, b) => p.basename(a).toLowerCase().compareTo(p.basename(b).toLowerCase()));
      files.addAll(inside);
    } on FileSystemException {
      skipped.add((path: path, reason: 'This folder could not be opened.'));
    }
  }

  final seen = {for (final e in existing) e.toLowerCase()};
  final todo = [
    for (final f in files)
      if (!_tempName.hasMatch(p.basename(f)) && seen.add(f.toLowerCase())) f,
  ];

  final pool = Pool(3);
  final results = await Future.wait([
    for (final path in todo)
      pool.run<Object>(() async {
        try {
          final info = await probe(path);
          final fixed = await isOnFixedDrive(path).catchError((_) => false); // unknown drive: never touch it
          return Clip(path: path, info: info, onFixedDrive: fixed);
        } on ProbeFailure catch (e) {
          return e.reason;
        } catch (_) {
          return 'This file could not be opened.';
        }
      }),
  ]);

  final clips = <Clip>[];
  for (var i = 0; i < todo.length; i++) {
    final r = results[i];
    r is Clip ? clips.add(r) : skipped.add((path: todo[i], reason: r as String));
  }
  return (clips: clips, skipped: skipped);
}
