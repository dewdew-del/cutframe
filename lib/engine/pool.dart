import 'dart:async';
import 'dart:collection';

/// Runs at most [size] tasks at once; the rest wait in order.
class Pool {
  final int size;
  int _running = 0;
  final _waiting = Queue<Completer<void>>();

  Pool(this.size) : assert(size > 0);

  Future<T> run<T>(Future<T> Function() task) async {
    if (_running >= size) {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    }
    _running++;
    try {
      return await task();
    } finally {
      _running--;
      if (_waiting.isNotEmpty) _waiting.removeFirst().complete();
    }
  }
}
