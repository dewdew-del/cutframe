import 'dart:async';
import 'dart:convert';
import 'dart:io';

class RunResult {
  final int exitCode;
  final String stdout, stderr;
  const RunResult(this.exitCode, this.stdout, this.stderr);
}

class ProcessTimeout implements Exception {
  final String exe;
  const ProcessTimeout(this.exe);
  @override
  String toString() => 'ProcessTimeout: $exe';
}

class CancelToken {
  final _done = Completer<void>();
  bool get isCancelled => _done.isCompleted;
  Future<void> get whenCancelled => _done.future;
  void cancel() {
    if (!_done.isCompleted) _done.complete();
  }
}

/// Runs the bundled ffmpeg/ffprobe.
class FfTools {
  final String ffmpeg, ffprobe;
  final Set<Process> _live = {};

  FfTools(this.ffmpeg, this.ffprobe);

  /// Next to the app's exe (the bundled copies), else whatever is on PATH (tests, dev).
  static FfTools locate() {
    final dir = File(Platform.resolvedExecutable).parent.path;
    String find(String name) {
      final bundled = File('$dir${Platform.pathSeparator}$name.exe');
      return bundled.existsSync() ? bundled.path : name;
    }

    return FfTools(find('ffmpeg'), find('ffprobe'));
  }

  Future<RunResult> run(
    String exe,
    List<String> args, {
    Duration? timeout,
    void Function(String line)? onStdoutLine,
    CancelToken? cancel,
  }) async {
    final p = await Process.start(exe, args);
    _live.add(p);
    final out = StringBuffer(), err = StringBuffer();
    final outDone = p.stdout.transform(utf8.decoder).transform(const LineSplitter()).forEach((line) {
      out.writeln(line);
      onStdoutLine?.call(line);
    });
    final errDone = p.stderr.transform(utf8.decoder).forEach(err.write);
    var timedOut = false;
    final timer = timeout == null
        ? null
        : Timer(timeout, () {
            timedOut = true;
            p.kill();
          });
    cancel?.whenCancelled.then((_) => p.kill());
    try {
      final code = await p.exitCode;
      await Future.wait([outDone, errDone]);
      if (timedOut) throw ProcessTimeout(exe);
      return RunResult(code, out.toString(), err.toString());
    } finally {
      timer?.cancel();
      _live.remove(p);
    }
  }

  /// Kills every running child; called when the app closes.
  void killAll() {
    for (final p in _live.toList()) {
      p.kill();
    }
    _live.clear();
  }
}
