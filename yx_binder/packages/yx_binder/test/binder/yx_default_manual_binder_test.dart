import 'dart:async';

import 'package:collection/collection.dart';
import 'package:test/test.dart';
import 'package:yx_binder/yx_binder.dart';

import '../support/regression_fixtures.dart';

void main() {
  group('YxDefaultManualBinder', () {
    test('addInput creates and initializes output when resolver matches',
        () async {
      final inits = <int>[];
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (i) => 'o$i',
        initOutput: (_, input) async => inits.add(input),
        disposeOutput: (_, __) async {},
      );
      final binder = YxDefaultManualBinder<int>(
        entries: [binding.resolving((i) => i.isOdd ? i : null)],
      );

      await binder.addInput(3.toInput());

      expect(binder.outputs.readOutput<String>(3.toInput()), 'o3');
      expect(inits, [3]);
      await binder.dispose();
    });

    test('addInput is no-op when resolver does not match', () async {
      var provided = 0;
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (_) {
          provided++;
          return '';
        },
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      );
      final binder = YxDefaultManualBinder<int>(
        entries: [binding.resolving((_) => null)],
      );

      await binder.addInput(1.toInput());

      expect(provided, 0);
      await binder.dispose();
    });

    test('addInput twice with same input does not double-init', () async {
      var initCount = 0;
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (i) => '$i',
        initOutput: (_, __) async => initCount++,
        disposeOutput: (_, __) async {},
      );
      final binder = YxDefaultManualBinder<int>(
        entries: [binding.resolving((i) => i)],
      );

      await binder.addInput(1.toInput());
      await binder.addInput(1.toInput());

      expect(initCount, 1);
      expect(binder.outputs.readOutput<String>(1.toInput()), '1');
      await binder.dispose();
    });

    test('removeInput is no-op when input was never added', () async {
      var disposeCount = 0;
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (i) => '$i',
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async => disposeCount++,
      );
      final binder = YxDefaultManualBinder<int>(
        entries: [binding.resolving((i) => i)],
      );

      await binder.removeInput(42.toInput());

      expect(disposeCount, 0);
      await binder.dispose();
    });

    test('removeInput disposes outputs for that input', () async {
      final disposed = <int>[];
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (i) => '$i',
        initOutput: (_, __) async {},
        disposeOutput: (_, input) async => disposed.add(input),
      );
      final binder = YxDefaultManualBinder<int>(
        entries: [binding.resolving((i) => i)],
      );
      await binder.addInput(5.toInput());

      await binder.removeInput(5.toInput());

      expect(disposed, [5]);
      expect(binder.outputs.readOutput<String>(5.toInput()), isNull);
      await binder.dispose();
    });

    test('replaceInputs drops stale outputs and adds new ones', () async {
      final disposed = <int>[];
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (i) => 'v$i',
        initOutput: (_, __) async {},
        disposeOutput: (_, input) async => disposed.add(input),
      );
      final binder = YxDefaultManualBinder<int>(
        entries: [binding.resolving((i) => i)],
      );
      await binder.replaceInputs([1.toInput()]);

      await binder.replaceInputs([2.toInput()]);

      expect(disposed, [1]);
      expect(binder.outputs.readOutput<String>(1.toInput()), isNull);
      expect(binder.outputs.readOutput<String>(2.toInput()), 'v2');
      await binder.dispose();
    });

    test('replaceInputs with empty iterable disposes all outputs', () async {
      final disposed = <int>[];
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (i) => '$i',
        initOutput: (_, __) async {},
        disposeOutput: (_, input) async => disposed.add(input),
      );
      final binder = YxDefaultManualBinder<int>(
        entries: [binding.resolving((i) => i)],
      );
      await binder.replaceInputs([9.toInput()]);

      await binder.replaceInputs(<YxBindingInput<int>>[]);

      expect(disposed, [9]);
      expect(binder.outputs.readOutput<String>(9.toInput()), isNull);
      await binder.dispose();
    });

    test('replaceInputs with identical set does not dispose or re-init',
        () async {
      var initCount = 0;
      var disposeCount = 0;
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (i) => '$i',
        initOutput: (_, __) async => initCount++,
        disposeOutput: (_, __) async => disposeCount++,
      );
      final binder = YxDefaultManualBinder<int>(
        entries: [binding.resolving((i) => i)],
      );
      await binder.replaceInputs([1.toInput(), 2.toInput()]);
      initCount = 0;
      disposeCount = 0;

      await binder.replaceInputs([1.toInput(), 2.toInput()]);

      expect(initCount, 0);
      expect(disposeCount, 0);
      await binder.dispose();
    });

    test('readRawOutputs maps inputs to outputs of the requested type',
        () async {
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (i) => 'n$i',
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      );
      final binder = YxDefaultManualBinder<int>(
        entries: [binding.resolving((i) => i)],
      );
      await binder.replaceInputs([1.toInput(), 2.toInput()]);

      final raw = binder.outputs.readRawOutputs<String>();

      expect(raw, {1.toInput(): 'n1', 2.toInput(): 'n2'});
      await binder.dispose();
    });

    test('readOutputById returns output without re-running resolver', () async {
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (_) => 'held',
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      );
      final binder = YxDefaultManualBinder<int>(
        entries: [binding.resolving((i) => i == 0 ? 'id0' : null)],
      );
      await binder.addInput(0.toInput());

      final byId = binder.outputs.readOutputById<String>('id0');

      expect(byId, 'held');
      await binder.dispose();
    });

    test('readAllOutputs returns all outputs of the requested type', () async {
      final strBinding = YxBinding<int, String>.anonymous(
        provideOutput: (i) => 's$i',
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      );
      final intBinding = YxBinding<int, int>.anonymous(
        provideOutput: (i) => i * 10,
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      );
      final binder = YxDefaultManualBinder<int>(
        entries: [
          strBinding.resolving((i) => i),
          intBinding.resolving((i) => i),
        ],
      );
      await binder.replaceInputs([1.toInput(), 2.toInput()]);

      final strings = binder.outputs.readAllOutputs<String>().toList();
      final ints = binder.outputs.readAllOutputs<int>().toList();

      expect(strings, unorderedEquals(['s1', 's2']));
      expect(ints, unorderedEquals([10, 20]));
      await binder.dispose();
    });

    test('readOutputStream emits values on each update', () async {
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (i) => 'v$i',
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      );
      final binder = YxDefaultManualBinder<int>(
        entries: [binding.resolving((i) => i)],
      );

      final values = <String?>[];
      final sub = binder.outputs
          .readOutputStream<String>(5.toInput())
          .listen(values.add);

      await binder.addInput(5.toInput());
      expect(values, ['v5']);

      await binder.removeInput(5.toInput());
      expect(values, ['v5', null]);

      await sub.cancel();
      await binder.dispose();
    });

    test('readOutputStreamById emits values on each update', () async {
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (i) => 'h$i',
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      );
      final binder = YxDefaultManualBinder<int>(
        entries: [binding.resolving((i) => 'key_$i')],
      );

      final values = <String?>[];
      final sub = binder.outputs
          .readOutputStreamById<String>('key_3')
          .listen(values.add);

      await binder.addInput(3.toInput());
      expect(values, ['h3']);

      await binder.removeInput(3.toInput());
      expect(values, ['h3', null]);

      await sub.cancel();
      await binder.dispose();
    });

    test('readAllOutputStream emits on each update', () async {
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (i) => '$i',
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      );
      final binder = YxDefaultManualBinder<int>(
        entries: [binding.resolving((i) => i)],
      );

      final snapshots = <List<String>>[];
      final sub = binder.outputs
          .readAllOutputStream<String>()
          .listen((it) => snapshots.add(it.toList()));

      await binder.addInput(1.toInput());
      await binder.addInput(2.toInput());

      expect(snapshots, [
        ['1'],
        unorderedEquals(['1', '2']),
      ]);

      await sub.cancel();
      await binder.dispose();
    });

    test('readRawOutputStream emits on each update', () async {
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (i) => 'r$i',
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      );
      final binder = YxDefaultManualBinder<int>(
        entries: [binding.resolving((i) => i)],
      );

      final snapshots = <Map<YxBindingInput<int>, String>>[];
      final sub =
          binder.outputs.readRawOutputStream<String>().listen(snapshots.add);

      await binder.addInput(1.toInput());
      expect(snapshots, [
        {1.toInput(): 'r1'},
      ]);

      await binder.addInput(2.toInput());
      expect(snapshots, [
        {1.toInput(): 'r1'},
        {1.toInput(): 'r1', 2.toInput(): 'r2'},
      ]);

      await sub.cancel();
      await binder.dispose();
    });

    test('custom inputEquality deduplicates inputs', () async {
      var initCount = 0;
      final binding = YxBinding<String, String>.anonymous(
        provideOutput: (s) => 'out:$s',
        initOutput: (_, __) async => initCount++,
        disposeOutput: (_, __) async {},
      );
      final binder = YxDefaultManualBinder<String>(
        inputEquality: EqualityBy((s) => s.toLowerCase()),
        entries: [binding.resolving((s) => s.toLowerCase())],
      );

      await binder.addInput('Hello'.toInput());
      await binder.addInput('hello'.toInput());

      expect(initCount, 1);
      await binder.dispose();
    });

    test('custom inputEquality used in removeInput matching', () async {
      final disposed = <String>[];
      final binding = YxBinding<String, String>.anonymous(
        provideOutput: (s) => 'out:$s',
        initOutput: (_, __) async {},
        disposeOutput: (_, input) async => disposed.add(input),
      );
      final binder = YxDefaultManualBinder<String>(
        inputEquality: EqualityBy((s) => s.toLowerCase()),
        entries: [binding.resolving((s) => s.toLowerCase())],
      );

      await binder.addInput('Hello'.toInput());
      await binder.removeInput('HELLO'.toInput());

      expect(disposed, ['Hello']);
      await binder.dispose();
    });

    test('dispose disposes all remaining outputs', () async {
      final disposed = <int>[];
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (i) => '$i',
        initOutput: (_, __) async {},
        disposeOutput: (_, input) async => disposed.add(input),
      );
      final binder = YxDefaultManualBinder<int>(
        entries: [binding.resolving((i) => i)],
      );
      await binder.replaceInputs([1.toInput(), 2.toInput(), 3.toInput()]);

      await binder.dispose();

      expect(disposed, unorderedEquals([1, 2, 3]));
    });

    test('initOutput failure still updates the output store', () async {
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (i) => 'v$i',
        initOutput: (_, __) async => throw Exception('init failed'),
        disposeOutput: (_, __) async {},
      );
      final binder = YxDefaultManualBinder<int>(
        entries: [binding.resolving((i) => i)],
      );

      await expectLater(binder.addInput(1.toInput()), throwsException);

      expect(binder.outputs.readOutput<String>(1.toInput()), 'v1');
      await binder.dispose();
    });

    test('disposeOutput failure still updates the output store', () async {
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (i) => 'v$i',
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async => throw Exception('dispose failed'),
      );
      final binder = YxDefaultManualBinder<int>(
        entries: [binding.resolving((i) => i)],
      );
      await binder.addInput(1.toInput());

      await expectLater(binder.removeInput(1.toInput()), throwsException);

      expect(binder.outputs.readOutput<String>(1.toInput()), isNull);
      await binder.dispose();
    });

    test('duplicate outputType in entries triggers assertion in debug', () {
      final a = YxBinding<int, String>.anonymous(
        provideOutput: (_) => '',
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      );
      final b = YxBinding<int, String>.anonymous(
        provideOutput: (_) => '',
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      );

      expect(
        () => YxDefaultManualBinder<int>(
          entries: [
            a.resolving((_) => 1),
            b.resolving((_) => 2),
          ],
        ),
        throwsA(isA<AssertionError>()),
      );
    });

    test('different inputs sharing the same YxOutputId produce a single output',
        () async {
      var provideCount = 0;
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (i) {
          provideCount++;
          return 'shared';
        },
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      );
      final binder = YxDefaultManualBinder<int>(
        entries: [binding.resolving((_) => 'same_id')],
      );

      await binder.replaceInputs([1.toInput(), 2.toInput(), 3.toInput()]);

      expect(provideCount, 1);
      expect(binder.outputs.readOutputById<String>('same_id'), 'shared');
      await binder.dispose();
    });

    test('prioritized entries dispose losing output on reconciliation',
        () async {
      final disposed = <String>[];
      final activeBinding = YxBinding<int, String>.anonymous(
        provideOutput: (i) => 'active:$i',
        initOutput: (_, __) async {},
        disposeOutput: (output, _) async => disposed.add(output),
      );
      final fallbackBinding = YxBinding<int, int>.anonymous(
        provideOutput: (i) => i,
        initOutput: (_, __) async {},
        disposeOutput: (output, _) async => disposed.add('fallback:$output'),
      );
      final binder = YxDefaultManualBinder<int>(
        entries: [
          ...activeBinding
              .resolving((i) => i > 10 ? i : null)
              .prioritizedOver(fallbackBinding.resolving((i) => i)),
        ],
      );

      await binder.replaceInputs([5.toInput()]);
      expect(binder.outputs.readOutput<int>(5.toInput()), 5);
      expect(binder.outputs.readOutput<String>(5.toInput()), isNull);

      await binder.replaceInputs([15.toInput()]);
      expect(binder.outputs.readOutput<String>(15.toInput()), 'active:15');
      expect(binder.outputs.readOutput<int>(15.toInput()), isNull);
      expect(disposed, ['fallback:5']);

      await binder.dispose();
    });

    group('named scopes', () {
      test('inputs with different scope names produce independent outputs',
          () async {
        var provideCount = 0;
        final binding = YxBinding<int, String>.anonymous(
          provideOutput: (i) {
            provideCount++;
            return 'v$i';
          },
          initOutput: (_, __) async {},
          disposeOutput: (_, __) async {},
        );
        final binder = YxDefaultManualBinder<int>(
          entries: [binding.resolving((i) => i)],
        );

        await binder.addInput(1.toScopedInput('a'));
        await binder.addInput(1.toScopedInput('b'));

        expect(provideCount, 2);
        expect(
          binder.outputs.readOutput<String>(1.toScopedInput('a')),
          'v1',
        );
        expect(
          binder.outputs.readOutput<String>(1.toScopedInput('b')),
          'v1',
        );

        await binder.dispose();
      });

      test('scopes with equal hash codes still get separate outputs', () async {
        final log = Log();
        final binder = YxDefaultManualBinder<int>(
          entries: [binding(log).resolving((i) => i)],
        );

        await binder.addInput(1.toScopedInput(SameHash()));
        await binder.addInput(1.toScopedInput(SameHash()));

        expect(log.provided, [1, 1]);
        expect(binder.outputs.readAllOutputs<String>(), ['v1', 'v1']);
        await binder.dispose();
      });

      test('removeInput disposes only the matching scoped cell', () async {
        final disposed = <String>[];
        final binding = YxBinding<int, String>.anonymous(
          provideOutput: (i) => 'v$i',
          initOutput: (_, __) async {},
          disposeOutput: (output, _) async => disposed.add(output),
        );
        final binder = YxDefaultManualBinder<int>(
          entries: [binding.resolving((i) => i)],
        );

        await binder.addInput(1.toScopedInput('a'));
        await binder.addInput(1.toScopedInput('b'));

        await binder.removeInput(1.toScopedInput('a'));

        expect(disposed, ['v1']);
        expect(
          binder.outputs.readOutput<String>(1.toScopedInput('b')),
          'v1',
        );

        await binder.dispose();
      });
    });

    test('a supertype read finds the prioritized entry', () async {
      YxBinderEntry<int> entry<T extends Object>({
        required T Function(int) provide,
        required YxOutputId? Function(int) resolve,
      }) =>
          YxBinding<int, T>.anonymous(
            provideOutput: provide,
            initOutput: (_, __) async {},
            disposeOutput: (_, __) async {},
          ).resolving(resolve);
      // Like ActiveOrderScope over IncomeOrderScope: odd ids are "active".
      final binder = YxDefaultManualBinder<int>(
        entries: [
          entry<int>(provide: (i) => i, resolve: (i) => i.isOdd ? i : null),
          entry<String>(provide: (i) => 'v$i', resolve: (i) => i),
        ].prioritized(),
      );
      await binder.replaceInputs([1.toInput(), 2.toInput()]);

      expect(binder.outputs.readOutputById<Object>(1), 1);
      expect(binder.outputs.readOutputById<Object>(2), 'v2');
      expect(binder.outputs.readOutput<Object>(1.toInput()), 1);
      expect(binder.outputs.readOutput<Object>(2.toInput()), 'v2');

      await binder.dispose();
    });

    group('shared output id', () {
      test('removeInput keeps output while another input still resolves to it',
          () async {
        final log = Log();
        final binder = YxDefaultManualBinder<int>(
          entries: [binding(log).resolving((_) => 'id')],
        );

        await binder.addInput(1.toInput());
        await binder.addInput(2.toInput());
        expect(log.provided, [1]);

        await binder.removeInput(1.toInput());
        expect(log.disposed, isEmpty);
        expect(binder.outputs.readOutput<String>(2.toInput()), 'v1');

        await binder.removeInput(2.toInput());
        expect(log.disposed, [1]);
        expect(binder.outputs.readOutputById<String>('id'), isNull);
        await binder.dispose();
      });

      test('removeInput after replaceInputs with a changed value disposes',
          () async {
        final log = Log();
        final binder = YxDefaultManualBinder<int>(
          // 10 and 11 describe the same entity (id = value ~/ 10).
          entries: [binding(log).resolving((i) => i ~/ 10)],
        );

        await binder.replaceInputs([10.toInput()]);
        await binder.replaceInputs([11.toInput()]);
        expect(log.provided, [10]);

        await binder.removeInput(11.toInput());

        expect(log.disposed, [10]);
        expect(binder.outputs.readOutputById<String>(1), isNull);
        await binder.dispose();
        expect(log.disposed, [10]);
      });

      test('addInput then replaceInputs then removeInput keeps ownership',
          () async {
        final log = Log();
        final binder = YxDefaultManualBinder<int>(
          entries: [binding(log).resolving((_) => 'id')],
        );

        await binder.addInput(1.toInput());
        await binder.replaceInputs([1.toInput(), 2.toInput()]);
        await binder.removeInput(2.toInput());

        expect(log.disposed, isEmpty);
        expect(binder.outputs.readOutputById<String>('id'), 'v1');

        await binder.removeInput(1.toInput());
        expect(log.disposed, [1]);
        await binder.dispose();
      });

      test('replaceInputs provides a shared output for the first input',
          () async {
        final log = Log();
        final binder = YxDefaultManualBinder<int>(
          entries: [binding(log).resolving((_) => 'id')],
        );

        await binder.replaceInputs([1.toInput(), 2.toInput(), 3.toInput()]);

        expect(log.provided, [1]);
        await binder.dispose();
      });
    });

    group('retry after a failed provideOutput', () {
      test('uses the input of the operation that retries', () async {
        final log = Log();
        final binder = YxDefaultManualBinder<int>(
          entries: [
            binding(
              log,
              provide: (i) => i == 1 ? throw StateError('provide') : 'ready',
            ).resolving((_) => 'id'),
          ],
        );

        await expectLater(binder.addInput(1.toInput()), throwsStateError);
        await binder.addInput(2.toInput());
        expect(log.provided, [1, 2]);
        expect(binder.outputs.readOutputById<String>('id'), 'ready');

        await binder.removeInput(1.toInput());
        await binder.addInput(3.toInput());
        expect(log.provided, [1, 2]);
        expect(binder.outputs.readOutputById<String>('id'), 'ready');

        await binder.removeInput(2.toInput());
        await binder.removeInput(3.toInput());
        expect(log.disposed, [2]);
        await binder.dispose();
      });

      test('provide(1) fails, remove(1), add(2) creates with 2', () async {
        final log = Log();
        final binder = YxDefaultManualBinder<int>(
          entries: [
            binding(
              log,
              provide: (i) => i == 1 ? throw StateError('provide') : 'v$i',
            ).resolving((_) => 'id'),
          ],
        );

        await expectLater(binder.addInput(1.toInput()), throwsStateError);
        await binder.removeInput(1.toInput());
        await binder.addInput(2.toInput());

        expect(log.provided, [1, 2]);
        expect(binder.outputs.readOutputById<String>('id'), 'v2');
        await binder.dispose();
      });
    });

    group('lifecycle errors', () {
      test('replaceInputs dispose failure removes output and finishes the rest',
          () async {
        final log = Log();
        final binder = YxDefaultManualBinder<int>(
          entries: [
            binding(
              log,
              dispose: (_, i) async {
                if (i == 1) {
                  throw StateError('dispose failed');
                }
              },
            ).resolving((i) => i),
          ],
        );

        await binder.replaceInputs([1.toInput(), 2.toInput()]);

        await expectLater(
          binder.replaceInputs([3.toInput()]),
          throwsStateError,
        );

        expect(log.disposed, unorderedEquals([1, 2]));
        expect(binder.outputs.readOutput<String>(1.toInput()), isNull);
        expect(binder.outputs.readOutput<String>(2.toInput()), isNull);
        expect(binder.outputs.readOutput<String>(3.toInput()), 'v3');

        // The stale output must not be disposed a second time.
        await binder.replaceInputs([3.toInput()]);
        await binder.dispose();
        expect(log.disposed, unorderedEquals([1, 2, 3]));
      });

      test('replaceInputs throws the dispose error and reports the init error',
          () async {
        final binder = YxDefaultManualBinder<int>(
          entries: [
            binding(
              Log(),
              init: (_, i) async {
                if (i == 2) {
                  throw StateError('init of 2 failed');
                }
              },
              dispose: (_, i) async {
                if (i == 1) {
                  throw StateError('dispose of 1 failed');
                }
              },
            ).resolving((i) => i),
          ],
        );
        await binder.addInput(1.toInput());

        Object? thrown;
        // The binder was created outside this zone: the errors after the first
        // go to the zone of the caller.
        final reported = await runCollectingErrors(() async {
          try {
            await binder.replaceInputs([2.toInput()]);
          } on StateError catch (error) {
            thrown = error;
          }
        });

        expect(
          thrown,
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'dispose of 1 failed',
          ),
        );
        expect(reported, [
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'init of 2 failed',
          ),
        ]);
        expect(binder.outputs.readOutput<String>(1.toInput()), isNull);
        expect(binder.outputs.readOutput<String>(2.toInput()), 'v2');
        await binder.dispose();
      });

      test('dispose reports the errors after the first to the zone', () async {
        final binder = YxDefaultManualBinder<int>(
          entries: [
            binding(
              Log(),
              dispose: (_, i) async => throw StateError('dispose of $i failed'),
            ).resolving((i) => i),
          ],
        );
        await binder.replaceInputs([1.toInput(), 2.toInput()]);

        Object? thrown;
        final reported = await runCollectingErrors(() async {
          try {
            await binder.dispose();
          } on StateError catch (error) {
            thrown = error;
          }
        });

        expect(
          thrown,
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'dispose of 1 failed',
          ),
        );
        expect(reported, [
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'dispose of 2 failed',
          ),
        ]);
      });

      test('provideOutput throw in one entry keeps outputs of other entries',
          () async {
        final strings = Log();
        final ints = <String>[];
        final binder = YxDefaultManualBinder<int>(
          entries: [
            binding(strings).resolving((i) => i),
            YxBinding<int, int>.anonymous(
              provideOutput: (_) => throw StateError('provide failed'),
              initOutput: (_, __) async {},
              disposeOutput: (_, __) async => ints.add('dispose'),
            ).resolving((i) => i),
          ],
        );

        await expectLater(binder.addInput(1.toInput()), throwsStateError);
        expect(binder.outputs.readOutput<String>(1.toInput()), 'v1');
        expect(binder.outputs.readOutput<int>(1.toInput()), isNull);

        await binder.removeInput(1.toInput());
        expect(strings.disposed, [1]);
        expect(ints, isEmpty);
        await binder.dispose();
      });

      test('synchronous initOutput throw still publishes the output', () async {
        final log = Log();
        final binder = YxDefaultManualBinder<int>(
          entries: [
            binding(log, init: (_, __) => throw StateError('sync init'))
                .resolving((i) => i),
          ],
        );

        await expectLater(binder.addInput(1.toInput()), throwsStateError);
        expect(binder.outputs.readOutput<String>(1.toInput()), 'v1');

        await binder.dispose();
        expect(log.disposed, [1]);
      });

      test('synchronous disposeOutput throw in removeInput removes output',
          () async {
        final log = Log();
        final binder = YxDefaultManualBinder<int>(
          entries: [
            binding(log, dispose: (_, __) => throw StateError('sync dispose'))
                .resolving((i) => i),
          ],
        );
        await binder.addInput(1.toInput());

        await expectLater(binder.removeInput(1.toInput()), throwsStateError);
        expect(binder.outputs.readOutput<String>(1.toInput()), isNull);
        await binder.dispose();
        expect(log.disposed, [1]);
      });

      test('provideOutput throw in replaceInputs still applies other changes',
          () async {
        final log = Log();
        final binder = YxDefaultManualBinder<int>(
          entries: [
            binding(
              log,
              provide: (i) => i == 2 ? throw StateError('provide') : 'v$i',
            ).resolving((i) => i),
          ],
        );
        await binder.replaceInputs([1.toInput()]);

        await expectLater(
          binder.replaceInputs([2.toInput(), 3.toInput()]),
          throwsStateError,
        );

        expect(log.disposed, [1]);
        expect(binder.outputs.readOutput<String>(1.toInput()), isNull);
        expect(binder.outputs.readOutput<String>(3.toInput()), 'v3');
        await binder.dispose();
      });

      test('removeInput keeps disposing other cells after a failure', () async {
        final ints = <int>[];
        final strings = Log();
        final binder = YxDefaultManualBinder<int>(
          entries: [
            binding(strings, dispose: (_, __) => throw StateError('sync'))
                .resolving((i) => i),
            YxBinding<int, int>.anonymous(
              provideOutput: (i) => i,
              initOutput: (_, __) async {},
              disposeOutput: (_, i) async => ints.add(i),
            ).resolving((i) => i),
          ],
        );
        await binder.addInput(1.toInput());

        await expectLater(binder.removeInput(1.toInput()), throwsStateError);
        expect(strings.disposed, [1]);
        expect(ints, [1]);
        expect(binder.outputs.readOutput<String>(1.toInput()), isNull);
        expect(binder.outputs.readOutput<int>(1.toInput()), isNull);
        await binder.dispose();
      });

      test('replace dispose failure keeps the live output untouched', () async {
        final log = Log();
        final binder = YxDefaultManualBinder<int>(
          entries: [
            binding(
              log,
              dispose: (_, i) =>
                  i == 1 ? throw StateError('dispose 1') : Future<void>.value(),
            ).resolving((i) => i),
          ],
        );
        await binder.replaceInputs([1.toInput(), 2.toInput()]);
        final kept = binder.outputs.readOutput<String>(2.toInput());

        await expectLater(
          binder.replaceInputs([2.toInput(), 3.toInput()]),
          throwsStateError,
        );
        expect(log.disposed, [1]);
        expect(binder.outputs.readOutput<String>(2.toInput()), same(kept));
        expect(binder.outputs.readOutput<String>(3.toInput()), 'v3');

        await binder.dispose();
        expect(log.disposed, unorderedEquals([1, 2, 3]));
      });
    });

    group('resolver errors', () {
      test('resolver throw in addInput leaves the binder unchanged', () async {
        var fail = true;
        final log = Log();
        final binder = YxDefaultManualBinder<int>(
          entries: [
            binding(log).resolving((i) => fail ? throw StateError('r') : i),
          ],
        );

        await expectLater(binder.addInput(1.toInput()), throwsStateError);
        expect(log.provided, isEmpty);

        fail = false;
        await binder.addInput(1.toInput());
        expect(binder.outputs.readOutput<String>(1.toInput()), 'v1');
        await binder.dispose();
      });

      test('resolver throw in replaceInputs leaves the binder unchanged',
          () async {
        final log = Log();
        final binder = YxDefaultManualBinder<int>(
          entries: [
            binding(log).resolving((i) => i == 2 ? throw StateError('r') : i),
          ],
        );
        await binder.replaceInputs([1.toInput()]);

        await expectLater(
          binder.replaceInputs([2.toInput(), 3.toInput()]),
          throwsStateError,
        );
        expect(log.disposed, isEmpty);
        expect(log.provided, [1]);
        expect(binder.outputs.readOutput<String>(1.toInput()), 'v1');

        // State is unchanged: removing 1 still disposes its output.
        await binder.removeInput(1.toInput());
        expect(log.disposed, [1]);
        await binder.dispose();
      });
    });

    group('removal before dispose completes', () {
      test('removeInput hides the output before dispose completes', () async {
        final finish = Completer<void>();
        final binder = YxDefaultManualBinder<int>(
          entries: [
            binding(Log(), dispose: (_, __) => finish.future)
                .resolving((i) => i),
          ],
        );
        await binder.addInput(1.toInput());

        final removing = binder.removeInput(1.toInput());
        await settle();
        expect(binder.outputs.readOutput<String>(1.toInput()), isNull);

        finish.complete();
        await removing;
        await binder.dispose();
      });

      test('replaceInputs hides removed outputs before dispose completes',
          () async {
        final finish = Completer<void>();
        final binder = YxDefaultManualBinder<int>(
          entries: [
            binding(
              Log(),
              dispose: (_, i) => i == 1 ? finish.future : Future.value(),
            ).resolving((i) => i),
          ],
        );
        await binder.replaceInputs([1.toInput(), 2.toInput()]);

        final replacing = binder.replaceInputs([2.toInput(), 3.toInput()]);
        await settle();
        expect(binder.outputs.readOutput<String>(1.toInput()), isNull);
        expect(binder.outputs.readOutput<String>(2.toInput()), 'v2');

        finish.complete();
        await replacing;
        expect(binder.outputs.readOutput<String>(3.toInput()), 'v3');
        await binder.dispose();
      });
    });

    group('input equality', () {
      test('manual inputEquality follows the binder equality and scope',
          () async {
        final a = AllEqual(1);
        final b = AllEqual(2);
        final binder = YxDefaultManualBinder<AllEqual>(
          inputEquality: const IdentityEquality<AllEqual>(),
          entries: const [],
        );

        expect(
          binder.inputEquality.equals(YxBindingInput(a), YxBindingInput(b)),
          isFalse,
        );
        expect(
          binder.inputEquality.equals(YxBindingInput(a), YxBindingInput(a)),
          isTrue,
        );
        expect(
          binder.inputEquality.equals(
            YxBindingInput(a),
            YxBindingInput.scoped(a, scope: 's'),
          ),
          isFalse,
        );
        await binder.dispose();
      });
    });

    group('replacement order', () {
      test('manual slow replace creates new outputs only after the dispose',
          () async {
        final finish = Completer<void>();
        final log = Log();
        final binder = YxDefaultManualBinder<int>(
          entries: [
            binding(
              log,
              dispose: (_, i) => i == 1 ? finish.future : Future<void>.value(),
            ).resolving((i) => i),
          ],
        );
        await binder.replaceInputs([1.toInput(), 2.toInput()]);

        final replacing = binder.replaceInputs([2.toInput(), 3.toInput()]);
        await settle();
        expect(log.provided, [1, 2]);
        expect(log.inited, [1, 2]);

        finish.complete();
        await replacing;
        expect(log.provided, [1, 2, 3]);
        await binder.dispose();
      });
    });

    group('raw outputs', () {
      test('raw outputs lookup and stream follow the binder equality',
          () async {
        final a = AllEqual(1);
        final b = AllEqual(2);
        final binder = YxDefaultManualBinder<AllEqual>(
          inputEquality: const IdentityEquality<AllEqual>(),
          entries: [
            YxBinding<AllEqual, String>.anonymous(
              provideOutput: (input) => 'v${input.id}',
              initOutput: (_, __) async {},
              disposeOutput: (_, __) async {},
            ).resolving((input) => input.id),
          ],
        );
        final snapshots = <Map<YxBindingInput<AllEqual>, String>>[];
        final subscription =
            binder.outputs.readRawOutputStream<String>().listen(snapshots.add);

        await binder.addInput(YxBindingInput(a));
        await binder.addInput(YxBindingInput(b));
        await settle();

        // A map literal would merge the keys: they are `==`.
        final hasBothOutputs = allOf(
          hasLength(2),
          containsPair(YxBindingInput(a), 'v1'),
          containsPair(YxBindingInput(b), 'v2'),
        );
        expect(binder.outputs.readRawOutputs<String>(), hasBothOutputs);
        expect(snapshots, [
          allOf(hasLength(1), containsPair(YxBindingInput(a), 'v1')),
          hasBothOutputs,
        ]);

        await subscription.cancel();
        await binder.dispose();
      });

      test('use the binder input equality as map keys', () async {
        final a = AllEqual(1);
        final b = AllEqual(2);
        final binder = YxDefaultManualBinder<AllEqual>(
          inputEquality: const IdentityEquality<AllEqual>(),
          entries: [
            YxBinding<AllEqual, String>.anonymous(
              provideOutput: (input) => 'v${input.id}',
              initOutput: (_, __) async {},
              disposeOutput: (_, __) async {},
            ).resolving((input) => input.id),
          ],
        );
        await binder.addInput(YxBindingInput(a));
        await binder.addInput(YxBindingInput(b));

        expect(
          binder.outputs.readAllOutputs<String>(),
          unorderedEquals(['v1', 'v2']),
        );
        expect(
          binder.outputs.readRawOutputs<String>().values,
          unorderedEquals(['v1', 'v2']),
        );
        await binder.dispose();
      });
    });

    group('dispose', () {
      test('concurrent dispose calls wait for the same disposal', () async {
        final finish = Completer<void>();
        final binder = YxDefaultManualBinder<int>(
          entries: [
            binding(Log(), dispose: (_, __) => finish.future)
                .resolving((i) => i),
          ],
        );
        await binder.addInput(1.toInput());

        var secondDone = false;
        final first = binder.dispose();
        final second = binder.dispose().then((_) => secondDone = true);
        await settle();
        expect(secondDone, isFalse);

        finish.complete();
        await Future.wait([first, second]);
        expect(secondDone, isTrue);
      });

      test('dispose waits for a slow dispose even after another one failed',
          () async {
        final slow = Completer<void>();
        final log = Log();
        final binder = YxDefaultManualBinder<int>(
          entries: [
            binding(
              log,
              dispose: (_, input) =>
                  input == 1 ? throw StateError('dispose') : slow.future,
            ).resolving((i) => i),
          ],
        );
        await binder.addInput(1.toInput());
        await binder.addInput(2.toInput());

        var done = false;
        final disposing = binder.dispose().whenComplete(() => done = true);
        await settle();

        expect(log.disposed, unorderedEquals([1, 2]));
        expect(done, isFalse);

        slow.complete();
        await expectLater(disposing, throwsStateError);
        expect(done, isTrue);
      });

      test('a second dispose completes without errors', () async {
        final log = Log();
        final binder = YxDefaultManualBinder<int>(
          entries: [binding(log).resolving((i) => i)],
        );
        await binder.addInput(1.toInput());

        await binder.dispose();
        await binder.dispose();
        expect(log.disposed, [1]);
      });
    });

    group('output streams', () {
      test('paused input stream still receives its pending value', () async {
        final binder = YxDefaultManualBinder<int>(
          entries: [binding(Log()).resolving((i) => i)],
        );
        final values = <String?>[];
        final done = Completer<void>();
        final subscription = binder.outputs
            .readOutputStream<String>(1.toInput())
            .listen(values.add, onDone: done.complete)
          ..pause();

        await binder.addInput(1.toInput());
        await binder.dispose();
        subscription.resume();
        await done.future;

        // The pending value first, then the removal published by dispose.
        expect(values, ['v1', null]);
      });
    });
  });
}
