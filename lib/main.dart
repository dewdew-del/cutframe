import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as p;

import 'engine/apply_job.dart';
import 'engine/apply_queue.dart';
import 'engine/commands.dart';
import 'engine/import.dart' as engine;
import 'engine/pool.dart';
import 'engine/probe.dart';
import 'engine/thumbnails.dart';
import 'engine/tools.dart';
import 'engine/win_file_ops.dart';
import 'models/clip.dart';
import 'player/mpv_playback.dart';
import 'session.dart';
import 'ui/app_services.dart';
import 'ui/shell.dart';
import 'ui/shortcuts.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  final tools = FfTools.locate();
  final work = p.join(Directory.systemTemp.path, 'cutframe');
  final session = Session();
  final services = buildServices(tools, session, work);
  runApp(CutFrameApp(session: session, services: services, tools: tools));
}

/// Real engine + player behind the screens' [AppServices].
AppServices buildServices(FfTools tools, Session session, String workDir) {
  const files = WinFileOps();
  final playback = MpvPlayback(logPath: p.join(workDir, 'logs', 'mpv.log'));
  final thumbs = ThumbnailCache(tools, dir: p.join(workDir, 'thumbs'));
  final keyframePool = Pool(3);
  final logs = p.join(workDir, 'logs');

  Future<ApplyResult> runOne(Clip clip, void Function(double) onProgress) async {
    // Our own player and thumbnail jobs must not hold the file while it is replaced.
    await playback.release(clip.path);
    thumbs.cancel(clip.path);
    return applyClip(
      clip,
      files: files,
      probeDuration: (path) async => (await probe(tools, path)).duration,
      onProgress: onProgress,
      ffmpeg: (args, onTime) async {
        final r = await tools.run(tools.ffmpeg, args, onStdoutLine: (line) {
          final t = parseProgressLine(line);
          if (t != null) onTime(t);
        });
        if (r.exitCode != 0) await _writeLog(logs, clip.path, args, r.stderr);
        return r.exitCode;
      },
    );
  }

  return AppServices(
    playback: playback,
    thumbs: thumbs,
    importPaths: (paths) => engine.importPaths(
      paths,
      existing: {for (final c in session.clips) c.path},
      probe: (path) => probe(tools, path),
      isOnFixedDrive: files.isOnFixedDrive,
    ),
    keyframes: (path) => keyframePool.run(() => readKeyframes(tools, path)),
    probe: (path) => probe(tools, path),
    newQueue: () => ApplyQueue(runOne: runOne),
    recycle: (path) async {
      await playback.release(path);
      thumbs.cancel(path);
      // mpv may need a moment to let go of the file.
      for (var i = 1; ; i++) {
        try {
          return await files.recycle(path);
        } catch (_) {
          if (i >= 5) rethrow;
          await Future<void>.delayed(const Duration(milliseconds: 300));
        }
      }
    },
  );
}

/// Raw ffmpeg output goes to a log file; the user only sees a plain sentence.
Future<void> _writeLog(String dir, String clipPath, List<String> args, String stderr) async {
  try {
    await Directory(dir).create(recursive: true);
    final stamp = DateTime.now().toIso8601String().replaceAll(RegExp(r'[:.]'), '-');
    await File(p.join(dir, '${p.basenameWithoutExtension(clipPath)}-$stamp.log'))
        .writeAsString('ffmpeg ${args.join(' ')}\n\n$stderr');
  } on FileSystemException {
    // a log we can't write is not worth failing the clip over
  }
}

class CutFrameApp extends StatefulWidget {
  final Session session;
  final AppServices services;
  final FfTools? tools;
  const CutFrameApp({super.key, required this.session, required this.services, this.tools});

  @override
  State<CutFrameApp> createState() => _CutFrameAppState();
}

class _CutFrameAppState extends State<CutFrameApp> {
  late final AppLifecycleListener _exit;

  @override
  void initState() {
    super.initState();
    _exit = AppLifecycleListener(onExitRequested: () async {
      widget.tools?.killAll();
      // a killed encode deletes its temp file when ffmpeg exits; give that a moment
      await Future<void>.delayed(const Duration(milliseconds: 800));
      await widget.services.playback.dispose();
      return AppExitResponse.exit;
    });
  }

  @override
  void dispose() {
    _exit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: lightThemeSetting,
    builder: (context, _, _) => MaterialApp(
      title: 'CutFrame',
      debugShowCheckedModeBanner: false,
      theme: cutFrameTheme,
      home: ShortcutsHost(
        session: widget.session,
        playback: widget.services.playback,
        child: CutFrameShell(session: widget.session, services: widget.services),
      ),
    ),
  );
}
