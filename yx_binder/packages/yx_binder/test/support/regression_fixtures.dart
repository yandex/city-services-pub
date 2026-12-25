import 'dart:async';

import 'package:yx_binder/yx_binder.dart';

/// All instances are `==`; only a custom equality tells them apart.
final class AllEqual {
  final int id;

  AllEqual(this.id);

  @override
  bool operator ==(Object other) => other is AllEqual;

  @override
  int get hashCode => 0;
}

/// All instances share one hash code; only identity tells them apart.
final class SameHash {
  @override
  int get hashCode => 0;

  @override
  bool operator ==(Object other) => identical(this, other);
}

/// Records lifecycle calls of a binding so tests can assert on them.
final class Log {
  final provided = <Object?>[];
  final inited = <Object?>[];
  final disposed = <Object?>[];
}

YxBinding<int, String> binding(
  Log log, {
  String Function(int input)? provide,
  Future<void> Function(String output, int input)? init,
  Future<void> Function(String output, int input)? dispose,
}) =>
    YxBinding<int, String>.anonymous(
      provideOutput: (input) {
        log.provided.add(input);

        return provide?.call(input) ?? 'v$input';
      },
      initOutput: (output, input) {
        log.inited.add(input);

        return init?.call(output, input) ?? Future<void>.value();
      },
      disposeOutput: (output, input) {
        log.disposed.add(input);

        return dispose?.call(output, input) ?? Future<void>.value();
      },
    );

Future<void> settle() => Future<void>.delayed(Duration.zero);

/// Collects errors that escape to the zone (auto binder lifecycle errors
/// have no caller to propagate to).
Future<List<Object>> runCollectingErrors(Future<void> Function() body) async {
  final errors = <Object>[];
  final done = Completer<void>();
  runZonedGuarded(
    () async {
      try {
        await body();
      } finally {
        done.complete();
      }
    },
    (error, _) => errors.add(error),
  );
  await done.future;
  await settle();

  return errors;
}
