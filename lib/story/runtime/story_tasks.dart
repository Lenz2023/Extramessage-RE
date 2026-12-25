import 'dart:async';

/// Ordered operations for one resource. A failed call reports to its caller
/// without poisoning the next operation (in particular, a pending cancel).
class StoryQueue {
  Future<void> _tail = Future.value();

  Future<void> enqueue(Future<void> Function() operation) {
    final result = _tail.then((_) => operation());
    _tail = result.catchError((Object _) {});
    return result;
  }
}

/// The OS notification IDs are shared by successive routes. A late schedule
/// must finish before cancellation, and cancellation before the next schedule.
class StoryReminders {
  StoryReminders(this._cancel);
  final Future<void> Function() _cancel;
  final _queue = StoryQueue();
  int _revision = 0;

  Future<void> schedule(Future<void> Function() send) {
    final revision = ++_revision;
    return _queue.enqueue(() async {
      if (revision == _revision) await send();
    });
  }

  Future<void> cancel() {
    _revision++;
    return _queue.enqueue(_cancel);
  }
}
