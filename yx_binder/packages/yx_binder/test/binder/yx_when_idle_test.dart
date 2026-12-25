import 'dart:async';

import 'package:test/test.dart';
import 'package:yx_binder/yx_binder.dart';

/// A binding whose init and dispose wait for [gate] of the given input.
YxBinding<int, String> _gated(
  Map<int, Completer<void>> gate, {
  List<String>? log,
  Object? initError,
}) =>
    YxBinding<int, String>.anonymous(
      provideOutput: (i) => 'v$i',
      initOutput: (_, i) async {
        log?.add('init $i');
        await gate[i]?.future;
        if (initError != null) {
          throw initError;
        }
      },
      disposeOutput: (_, i) async {
        log?.add('dispose $i');
        await gate[-i]?.future;
      },
    );

void main() {
  group('YxDefaultAutoBinder.whenIdle', () {
    test('waits for a slow init requested before the call', () async {
      final gate = {1: Completer<void>()};
      final binder = YxDefaultAutoBinder<int>(
        entries: [_gated(gate).resolving((i) => i)],
      );
      addTearDown(binder.dispose);
      var idle = false;

      binder.bind<String>(1.toInput());
      final waiting = binder.whenIdle().then((_) => idle = true);
      await pumpEventQueue();

      expect(idle, isFalse);

      gate[1]!.complete();
      await waiting;

      expect(binder.outputs.readOutput<String>(1.toInput()), 'v1');
    });

    test('does not wait for operations requested after the call', () async {
      final gate = {2: Completer<void>()};
      final binder = YxDefaultAutoBinder<int>(
        entries: [_gated(gate).resolving((i) => i)],
      );
      addTearDown(() {
        gate[2]!.complete();

        return binder.dispose();
      });

      binder.bind<String>(1.toInput());
      final waiting = binder.whenIdle();
      binder.bind<String>(2.toInput());
      await waiting;

      expect(binder.outputs.readOutput<String>(1.toInput()), 'v1');
      expect(binder.outputs.readOutput<String>(2.toInput()), isNull);
    });

    test('completes when dispose completes, even if dispose fails', () async {
      final error = StateError('dispose');
      final binder = YxDefaultAutoBinder<int>(
        entries: [
          YxBinding<int, String>.anonymous(
            provideOutput: (i) => 'v$i',
            initOutput: (_, __) async {},
            disposeOutput: (_, __) async => throw error,
          ).resolving((i) => i),
        ],
      );
      binder.bind<String>(1.toInput());
      await binder.whenIdle();

      final disposing = binder.dispose();
      final errorCheck = expectLater(disposing, throwsA(same(error)));

      await binder.whenIdle();
      await errorCheck;
    });

    test('completes when the binder is disposed while waiting', () async {
      final gate = {1: Completer<void>()};
      final binder = YxDefaultAutoBinder<int>(
        entries: [_gated(gate).resolving((i) => i)],
      );
      binder.bind<String>(1.toInput());
      final waiting = binder.whenIdle();
      await pumpEventQueue();

      final disposing = binder.dispose();
      gate[1]!.complete();
      await waiting;
      await disposing;

      expect(binder.outputs.readAllOutputs<String>(), isEmpty);
    });
  });

  group('YxDefaultManualBinder.whenIdle', () {
    test('waits for earlier operations and does not rethrow', () async {
      final error = StateError('init');
      final gate = {1: Completer<void>()};
      final binder = YxManualBinder.create<int>(
        entries: [_gated(gate, initError: error).resolving((i) => i)],
      );
      addTearDown(binder.dispose);
      var idle = false;

      final adding = binder.addInput(1.toInput());
      final waiting = binder.whenIdle().then((_) => idle = true);
      await pumpEventQueue();

      expect(idle, isFalse);

      gate[1]!.complete();
      await expectLater(adding, throwsA(same(error)));
      await waiting;

      expect(idle, isTrue);
    });

    test('completes after dispose', () async {
      final binder = YxManualBinder.create<int>(
        entries: [_gated({}).resolving((i) => i)],
      );
      await binder.addInput(1.toInput());
      final disposing = binder.dispose();

      await binder.whenIdle();
      await disposing;

      expect(binder.outputs.readAllOutputs<String>(), isEmpty);
    });
  });

  group('whenIdle across error zones', () {
    for (final manual in [false, true]) {
      for (final failDispose in [false, true]) {
        final mode = manual ? 'manual' : 'auto';
        final phase = failDispose ? 'dispose' : 'init';

        test('$mode completes after a failed $phase in another zone', () async {
          final entered = Completer<void>();
          final gate = Completer<void>();
          final errors = <Object>[];
          final error = StateError(phase);
          late Zone ownerZone;
          late Future<void> Function() whenIdle;
          late Future<void> Function() dispose;
          late YxBindingOutputReadable<int> outputs;

          Future<void> fail() async {
            entered.complete();
            await gate.future;
            throw error;
          }

          runZonedGuarded(
            () {
              ownerZone = Zone.current;
              final entries = [
                YxBinding<int, String>.anonymous(
                  provideOutput: (i) => 'v$i',
                  initOutput: (_, __) async {
                    if (!failDispose) {
                      await fail();
                    }
                  },
                  disposeOutput: (_, __) async {
                    if (failDispose) {
                      await fail();
                    }
                  },
                ).resolving((i) => i),
              ];

              if (manual) {
                final binder = YxManualBinder.create<int>(entries: entries);
                whenIdle = binder.whenIdle;
                dispose = binder.dispose;
                outputs = binder.outputs;
                // Deliberately ignored: the error must reach the owner zone.
                binder.addInput(1.toInput());
              } else {
                final binder = YxAutoBinder.create<int>(entries: entries);
                whenIdle = binder.whenIdle;
                dispose = binder.dispose;
                outputs = binder.outputs;
                binder.bind<String>(1.toInput());
              }
            },
            (error, _) => errors.add(error),
          );

          addTearDown(() async {
            if (!gate.isCompleted) {
              gate.complete();
            }

            if (!failDispose) {
              await ownerZone.run(dispose);
            }
          });

          if (failDispose) {
            await whenIdle();
            // Deliberately ignored: whenIdle must not consume dispose errors.
            ownerZone.run(dispose);
          }

          await entered.future;
          var idle = false;
          final waiting = whenIdle().then((_) => idle = true);
          await pumpEventQueue();
          expect(idle, isFalse);

          gate.complete();
          await waiting.timeout(const Duration(seconds: 1));
          await pumpEventQueue();

          expect(idle, isTrue);
          expect(errors, [same(error)]);
          expect(
            outputs.readAllOutputs<String>(),
            failDispose ? isEmpty : ['v1'],
          );
          // Repeated calls must finish as well, including after disposal.
          await whenIdle().timeout(const Duration(seconds: 1));
        });
      }
    }
  });

  group('dispose across error zones', () {
    for (final manual in [false, true]) {
      for (final asyncError in [false, true]) {
        final mode = manual ? 'manual' : 'auto';
        final failure = asyncError ? 'async' : 'sync';

        test('$mode shares a failed $failure disposal across error zones',
            () async {
          final gate = Completer<void>();
          final disposed = <int>[];
          final uncaught = <Object>[];
          final error = StateError('dispose');
          final stackTrace = StackTrace.fromString('$mode $failure dispose');
          late Future<void> Function() whenIdle;
          late Future<void> Function() dispose;
          late YxBindingOutputReadable<int> outputs;
          final entries = [
            YxBinding<int, String>.anonymous(
              provideOutput: (i) => 'v$i',
              initOutput: (_, __) async {},
              disposeOutput: (_, input) {
                disposed.add(input);

                if (input == 2) {
                  return gate.future;
                }

                if (asyncError) {
                  return Future<void>.error(error, stackTrace);
                }

                Error.throwWithStackTrace(error, stackTrace);
              },
            ).resolving((i) => i),
          ];

          if (manual) {
            final binder = YxManualBinder.create<int>(entries: entries);
            whenIdle = binder.whenIdle;
            dispose = binder.dispose;
            outputs = binder.outputs;
            await binder.addInput(1.toInput());
            await binder.addInput(2.toInput());
          } else {
            final binder = YxAutoBinder.create<int>(entries: entries);
            whenIdle = binder.whenIdle;
            dispose = binder.dispose;
            outputs = binder.outputs;
            binder.bind<String>(1.toInput());
            binder.bind<String>(2.toInput());
            await whenIdle();
          }

          addTearDown(() {
            if (!gate.isCompleted) {
              gate.complete();
            }
          });

          Future<AsyncError?> inErrorZone(Future<void> Function() action) =>
              runZonedGuarded<Future<AsyncError?>>(
                () async {
                  try {
                    await action().timeout(const Duration(seconds: 1));
                  } on Object catch (error, stackTrace) {
                    return AsyncError(error, stackTrace);
                  }

                  return null;
                },
                (error, _) => uncaught.add(error),
              )!;

          var firstDone = false;
          var secondDone = false;
          var idle = false;
          final first = inErrorZone(dispose).then((result) {
            firstDone = true;

            return result;
          });
          final second = inErrorZone(dispose).then((result) {
            secondDone = true;

            return result;
          });
          final waiting = inErrorZone(whenIdle).then((result) {
            idle = true;

            return result;
          });
          await pumpEventQueue();

          expect(disposed, unorderedEquals([1, 2]));
          expect(outputs.readAllOutputs<String>(), isEmpty);
          expect(firstDone, isFalse);
          expect(secondDone, isFalse);
          expect(idle, isFalse);

          gate.complete();
          final firstError = await first;
          final secondError = await second;
          await expectLater(waiting, completion(isNull));
          final repeatedError = await inErrorZone(dispose);

          expect(
            [firstError, secondError, repeatedError],
            everyElement(
              isA<AsyncError>()
                  .having((result) => result.error, 'error', same(error))
                  .having(
                    (result) => '${result.stackTrace}',
                    'stackTrace',
                    '$stackTrace',
                  ),
            ),
          );
          expect(firstDone, isTrue);
          expect(secondDone, isTrue);
          expect(idle, isTrue);
          await expectLater(inErrorZone(whenIdle), completion(isNull));
          await pumpEventQueue();

          expect(disposed, unorderedEquals([1, 2]));
          expect(uncaught, isEmpty);
        });
      }
    }
  });
}
