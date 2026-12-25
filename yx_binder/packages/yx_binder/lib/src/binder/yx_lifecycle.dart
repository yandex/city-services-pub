import 'dart:async';

import 'package:meta/meta.dart';
import 'package:yx_binder/src/binder/yx_binding_output_store.dart';

/// Calls [action] and converts a synchronous throw into a failed future,
/// so synchronous and asynchronous lifecycle failures are handled alike.
@internal
Future<void> guardAction(Future<void> Function() action) {
  try {
    return action();
  } on Object catch (error, stackTrace) {
    return Future<void>.error(error, stackTrace);
  }
}

@internal
extension YxBindingOutputCellDispose<Input> on YxBindingOutputCell<Input> {
  /// Disposes the output held by this cell, never throwing synchronously.
  Future<void> dispose() => guardAction(
        () => binding.disposeOutput(output: output, input: input.value),
      );
}

/// Waits for all [futures] and returns their failures, in the order they
/// happened, instead of throwing.
///
/// One listener per future, as in [Future.wait], which drops every failure
/// after the first.
@internal
Future<List<AsyncError>> settleAll(List<Future<void>> futures) {
  final errors = <AsyncError>[];
  var remaining = futures.length;

  if (remaining == 0) {
    return Future.value(errors);
  }

  final completer = Completer<List<AsyncError>>();

  void settle() {
    if (--remaining == 0) {
      completer.complete(errors);
    }
  }

  for (final future in futures) {
    future.then(
      (_) => settle(),
      onError: (Object error, StackTrace stackTrace) {
        errors.add(AsyncError(error, stackTrace));
        settle();
      },
    );
  }

  return completer.future;
}

/// Throws the first of [errors], if any. The others are reported to [zone]
/// as uncaught errors, so no failure is lost.
@internal
void throwFirst(List<AsyncError> errors, {required Zone zone}) {
  if (errors.isEmpty) {
    return;
  }

  for (final error in errors.skip(1)) {
    zone.handleUncaughtError(error.error, error.stackTrace);
  }

  final first = errors.first;
  Error.throwWithStackTrace(first.error, first.stackTrace);
}

@internal
extension YxLifecycleFuture on Future<void> {
  /// Returns a failure as a value so completion can cross error-zone
  /// boundaries.
  Future<AsyncError?> captureError() async {
    try {
      await this;

      return null;
    } on Object catch (error, stackTrace) {
      return AsyncError(error, stackTrace);
    }
  }
}
