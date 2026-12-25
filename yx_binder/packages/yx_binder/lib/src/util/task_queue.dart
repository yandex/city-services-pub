import 'dart:async';

import 'package:meta/meta.dart';

/// A queued task. [callerZone] is the zone [TaskQueue.add] was called in;
/// the task itself runs in the zone the queue was created in.
@internal
typedef HandlerCallback = Future<void> Function(Zone callerZone);

@internal
final class TaskQueue {
  final _eventController = StreamController<HandleTask>.broadcast();
  final _tasks = <HandleTask>[];

  /// Successful completion of the last added task, even if the task failed.
  /// Unlike an error future, this signal can cross error-zone boundaries.
  Future<void>? _lastTask;

  late final StreamSubscription<HandleTask> _eventTaskSub;

  bool get isDisposed => _eventController.isClosed;

  TaskQueue() {
    _eventTaskSub = _onTask();
  }

  Future<void> add(HandlerCallback handler) async {
    if (isDisposed) {
      throw StateError('Cannot add new task after calling close');
    }

    final task = HandleTask(handler, Zone.current);
    _lastTask = task.future;
    _eventController.add(task);
    await task.future;

    final error = task.error;

    if (error != null) {
      Error.throwWithStackTrace(error.error, error.stackTrace);
    }
  }

  /// Completes when every task added before this call is done: completed,
  /// failed or cancelled. Task errors are not rethrown.
  Future<void> whenIdle() async {
    final lastTask = _lastTask;

    if (lastTask != null) {
      await lastTask;
    }
  }

  Future<void> dispose() async {
    await _eventController.close();
    for (final task in _tasks) {
      task.cancel();
    }
    await Future.wait<void>(_tasks.map((e) => e.future));
    // Nothing to wait for: the stream is closed and drained, so the
    // subscription is already done. For a done subscription the SDK returns
    // a future bound to the root zone; awaiting it would hang dispose()
    // under fake async (package:fake_async).
    _eventTaskSub.cancel();
  }

  StreamSubscription<HandleTask> _onTask() {
    final subscription = _eventController.stream.asyncExpand(
      (task) {
        final controller = StreamController<HandleTask>.broadcast(
          sync: true,
          onCancel: task.cancel,
        );

        void onBegin() {
          _tasks.add(task);
        }

        void onComplete() {
          _tasks.remove(task);
          if (!controller.isClosed) {
            controller.close();
          }
        }

        task.handle(onBegin, onComplete);
        return controller.stream;
      },
    ).listen(null);
    return subscription;
  }
}

@internal
class HandleTask {
  final HandlerCallback handler;

  /// The zone [TaskQueue.add] was called in.
  final Zone callerZone;

  final _completer = Completer<void>();
  AsyncError? _error;

  var _isCanceled = false;
  var _isCompleted = false;

  bool get isDone => _isCanceled || _isCompleted;
  bool get isCanceled => _isCanceled;

  /// Completion only: [TaskQueue.add] forwards [error] to the caller.
  Future<void> get future => _completer.future;
  AsyncError? get error => _error;

  HandleTask(this.handler, this.callerZone);

  Future<void> handle(
    void Function() onBegin,
    void Function() onComplete,
  ) async {
    try {
      if (isCanceled) {
        return;
      }
      onBegin();

      await handler(callerZone);
    } on Object catch (error, stackTrace) {
      completeError(error, stackTrace);
    } finally {
      complete();
      onComplete();
    }
  }

  void cancel() {
    if (isDone) {
      return;
    }

    _isCanceled = true;
    if (!_completer.isCompleted) {
      _completer.complete();
    }
  }

  void complete() {
    if (isDone) {
      return;
    }

    _isCompleted = true;
    if (!_completer.isCompleted) {
      _completer.complete();
    }
  }

  void completeError(Object error, StackTrace stackTrace) {
    if (isDone) {
      return;
    }

    _error = AsyncError(error, stackTrace);
    complete();
  }
}
