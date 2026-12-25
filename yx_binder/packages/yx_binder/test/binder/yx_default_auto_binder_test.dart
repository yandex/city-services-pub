import 'dart:async';

import 'package:collection/collection.dart';
import 'package:test/test.dart';
import 'package:yx_binder/yx_binder.dart';

import '../support/regression_fixtures.dart';

void main() {
  group('YxDefaultAutoBinder', () {
    test('bind creates output on first bind; second bind shares instance',
        () async {
      var provideCount = 0;
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (i) {
          provideCount++;
          return 'x$i';
        },
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      );
      final binder = YxDefaultAutoBinder<int>(
        entries: [binding.resolving((i) => i)],
      );

      binder.bind<String>(1.toInput());
      await Future<void>.delayed(Duration.zero);
      binder.bind<String>(1.toInput());
      await Future<void>.delayed(Duration.zero);

      expect(provideCount, 1);
      expect(binder.outputs.readOutput<String>(1.toInput()), 'x1');
      await binder.dispose();
    });

    test('unbind disposes only after last consumer unbinds', () async {
      final disposed = <int>[];
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (i) => '$i',
        initOutput: (_, __) async {},
        disposeOutput: (_, input) async => disposed.add(input),
      );
      final binder = YxDefaultAutoBinder<int>(
        entries: [binding.resolving((i) => i)],
      );

      binder.bind<String>(7.toInput());
      await Future<void>.delayed(Duration.zero);
      binder.bind<String>(7.toInput());

      binder.unbind<String>(7.toInput());
      await Future<void>.delayed(Duration.zero);

      expect(disposed, isEmpty);
      expect(binder.outputs.readOutput<String>(7.toInput()), '7');

      binder.unbind<String>(7.toInput());
      await Future<void>.delayed(Duration.zero);
      expect(disposed, [7]);
      await binder.dispose();
    });

    test('bind only activates requested output types', () async {
      var strings = 0;
      var ints = 0;
      final strBinding = YxBinding<int, String>.anonymous(
        provideOutput: (i) {
          strings++;
          return 's$i';
        },
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      );
      final intBinding = YxBinding<int, int>.anonymous(
        provideOutput: (i) {
          ints++;
          return i * 10;
        },
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      );
      final binder = YxDefaultAutoBinder<int>(
        entries: [
          strBinding.resolving((i) => i),
          intBinding.resolving((i) => i),
        ],
      );

      binder.bind<String>(3.toInput());
      await Future<void>.delayed(Duration.zero);

      expect(strings, 1);
      expect(ints, 0);
      expect(binder.outputs.readOutput<String>(3.toInput()), 's3');
      expect(binder.outputs.readOutput<int>(3.toInput()), isNull);

      binder.bind<int>(3.toInput());
      await Future<void>.delayed(Duration.zero);

      expect(strings, 1);
      expect(ints, 1);
      expect(binder.outputs.readOutput<int>(3.toInput()), 30);

      await binder.dispose();
    });

    test('unbind disposes one output type while others stay', () async {
      final strBinding = YxBinding<int, String>.anonymous(
        provideOutput: (i) => '$i',
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      );
      final intBinding = YxBinding<int, int>.anonymous(
        provideOutput: (i) => i,
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      );
      final binder = YxDefaultAutoBinder<int>(
        entries: [
          strBinding.resolving((i) => i),
          intBinding.resolving((i) => i),
        ],
      );

      binder.bind<String>(5.toInput());
      binder.bind<int>(5.toInput());
      await Future<void>.delayed(Duration.zero);

      binder.unbind<String>(5.toInput());
      await Future<void>.delayed(Duration.zero);

      expect(binder.outputs.readOutput<String>(5.toInput()), isNull);
      expect(binder.outputs.readOutput<int>(5.toInput()), 5);

      binder.unbind<int>(5.toInput());
      await Future<void>.delayed(Duration.zero);

      expect(binder.outputs.readOutput<int>(5.toInput()), isNull);

      await binder.dispose();
    });

    test('bind with no resolving entry type asserts in debug', () async {
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (i) => '$i',
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      );
      final binder = YxDefaultAutoBinder<int>(
        entries: [binding.resolving((i) => i)],
      );

      expect(
        () => binder.bind<int>(1.toInput()),
        throwsA(isA<AssertionError>()),
      );

      await binder.dispose();
    });

    test('unbind with no prior bind is no-op', () async {
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (i) => '$i',
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      );
      final binder = YxDefaultAutoBinder<int>(
        entries: [binding.resolving((i) => i)],
      );

      binder.unbind<String>(99.toInput());
      await Future<void>.delayed(Duration.zero);

      expect(binder.outputs.readOutput<String>(99.toInput()), isNull);
      await binder.dispose();
    });

    test('dispose disposes all remaining outputs', () async {
      final disposed = <int>[];
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (i) => '$i',
        initOutput: (_, __) async {},
        disposeOutput: (_, input) async => disposed.add(input),
      );
      final binder = YxDefaultAutoBinder<int>(
        entries: [binding.resolving((i) => i)],
      );

      binder.bind<String>(1.toInput());
      binder.bind<String>(2.toInput());
      await Future<void>.delayed(Duration.zero);

      await binder.dispose();

      expect(disposed, unorderedEquals([1, 2]));
    });

    test('readOutputStream emits on bind and unbind', () async {
      final binding = YxBinding<int, String>.anonymous(
        provideOutput: (i) => 'v$i',
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      );
      final binder = YxDefaultAutoBinder<int>(
        entries: [binding.resolving((i) => i)],
      );

      final values = <String?>[];
      final sub = binder.outputs
          .readOutputStream<String>(5.toInput())
          .listen(values.add);

      binder.bind<String>(5.toInput());
      await Future<void>.delayed(Duration.zero);
      expect(values, ['v5']);

      binder.unbind<String>(5.toInput());
      await Future<void>.delayed(Duration.zero);
      expect(values, ['v5', null]);

      await sub.cancel();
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
        () => YxDefaultAutoBinder<int>(
          entries: [a.resolving((_) => 1), b.resolving((_) => 2)],
        ),
        throwsA(isA<AssertionError>()),
      );
    });

    group('named scopes', () {
      test(
          'inputs with distinct scope names produce independent outputs '
          'without affecting the shared cell', () async {
        var provideCount = 0;
        final binding = YxBinding<int, String>.anonymous(
          provideOutput: (i) {
            provideCount++;
            return 'v$i#$provideCount';
          },
          initOutput: (_, __) async {},
          disposeOutput: (_, __) async {},
        );
        final binder = YxDefaultAutoBinder<int>(
          entries: [binding.resolving((i) => i)],
        );

        final a = 1.toScopedInput('a');
        final b = 1.toScopedInput('b');

        binder.bind<String>(a);
        binder.bind<String>(b);
        await Future<void>.delayed(Duration.zero);

        expect(provideCount, 2);
        expect(binder.outputs.readOutput<String>(a), 'v1#1');
        expect(binder.outputs.readOutput<String>(b), 'v1#2');
        expect(binder.outputs.readOutput<String>(1.toInput()), isNull);

        await binder.dispose();
      });

      test('scoped inputs sharing the same scope name share an output',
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
        final binder = YxDefaultAutoBinder<int>(
          entries: [binding.resolving((i) => i)],
        );

        binder.bind<String>(1.toScopedInput('cart'));
        binder.bind<String>(1.toScopedInput('cart'));
        await Future<void>.delayed(Duration.zero);

        expect(provideCount, 1);
        expect(
          binder.outputs.readOutput<String>(1.toScopedInput('cart')),
          'v1',
        );
        await binder.dispose();
      });

      test('different scope names keep outputs alive independently', () async {
        final disposed = <String>[];
        final binding = YxBinding<int, String>.anonymous(
          provideOutput: (i) => 'v$i',
          initOutput: (_, __) async {},
          disposeOutput: (output, _) async => disposed.add(output),
        );
        final binder = YxDefaultAutoBinder<int>(
          entries: [binding.resolving((i) => i)],
        );

        binder.bind<String>(1.toScopedInput('a'));
        binder.bind<String>(1.toScopedInput('b'));
        await Future<void>.delayed(Duration.zero);

        binder.unbind<String>(1.toScopedInput('a'));
        await Future<void>.delayed(Duration.zero);

        expect(disposed, ['v1']);
        expect(
          binder.outputs.readOutput<String>(1.toScopedInput('a')),
          isNull,
        );
        expect(
          binder.outputs.readOutput<String>(1.toScopedInput('b')),
          'v1',
        );

        await binder.dispose();
      });

      test('shared and scoped inputs for the same value are independent',
          () async {
        var provideCount = 0;
        final binding = YxBinding<int, String>.anonymous(
          provideOutput: (i) {
            provideCount++;
            return 'v';
          },
          initOutput: (_, __) async {},
          disposeOutput: (_, __) async {},
        );
        final binder = YxDefaultAutoBinder<int>(
          entries: [binding.resolving((i) => i)],
        );

        binder.bind<String>(1.toInput());
        binder.bind<String>(1.toScopedInput('private'));
        await Future<void>.delayed(Duration.zero);

        expect(provideCount, 2);
        await binder.dispose();
      });

      test('scopes with equal hash codes still get separate outputs', () async {
        final log = Log();
        final binder = YxDefaultAutoBinder<int>(
          entries: [binding(log).resolving((i) => i)],
        );

        binder
          ..bind<String>(1.toScopedInput(SameHash()))
          ..bind<String>(1.toScopedInput(SameHash()));
        await settle();

        expect(log.provided, [1, 1]);
        expect(binder.outputs.readAllOutputs<String>(), ['v1', 'v1']);
        await binder.dispose();
      });

      test('readOutputStreamById with a scope name picks the correct cell',
          () async {
        final binding = YxBinding<int, String>.anonymous(
          provideOutput: (i) => 'v$i',
          initOutput: (_, __) async {},
          disposeOutput: (_, __) async {},
        );
        final binder = YxDefaultAutoBinder<int>(
          entries: [binding.resolving((i) => 'id_$i')],
        );

        const scope = 'cart';
        final sharedValues = <String?>[];
        final scopedValues = <String?>[];
        final sharedSub = binder.outputs
            .readOutputStreamById<String>('id_1')
            .listen((value) => sharedValues.add(value));
        final scopedSub = binder.outputs
            .readOutputStreamById<String>('id_1', scope: scope)
            .listen((value) => scopedValues.add(value));

        binder.bind<String>(1.toInput());
        binder.bind<String>(1.toScopedInput(scope));
        await Future<void>.delayed(Duration.zero);

        expect(sharedValues, ['v1']);
        expect(scopedValues, [null, 'v1']);

        binder.unbind<String>(1.toInput());
        await Future<void>.delayed(Duration.zero);

        expect(sharedValues, ['v1', null]);
        expect(scopedValues, [null, 'v1']);

        await sharedSub.cancel();
        await scopedSub.cancel();
        await binder.dispose();
      });
    });

    group('bind result', () {
      YxBinding<int, String> stringBinding() =>
          YxBinding<int, String>.anonymous(
            provideOutput: (i) => 'v$i',
            initOutput: (_, __) async {},
            disposeOutput: (_, __) async {},
          );

      test('returns the resolved id, or null if none', () async {
        final binder = YxDefaultAutoBinder<int>(
          entries: [
            stringBinding().resolving((i) => i.isOdd ? 'id$i' : null),
          ],
        );

        expect(binder.bind<String>(1.toInput()), 'id1');
        // Another consumer of the bound input gets the same id.
        expect(binder.bind<String>(1.toInput()), 'id1');
        expect(binder.bind<String>(2.toInput()), isNull);
        await Future<void>.delayed(Duration.zero);

        expect(binder.outputs.readOutputById<String>('id1'), 'v1');

        await binder.dispose();
      });

      test('returns the scoped id; read it with the input scope', () async {
        final binder = YxDefaultAutoBinder<int>(
          entries: [stringBinding().resolving((i) => i)],
        );
        final input = 1.toScopedInput('a');

        final id = binder.bind<String>(input);
        await Future<void>.delayed(Duration.zero);

        expect(id, 1);
        expect(binder.outputs.readOutputById<String>(id!), isNull);
        expect(
          binder.outputs.readOutputById<String>(id, scope: input.scope),
          'v1',
        );
        await binder.dispose();
      });
    });

    test('different binders do not wait for each other', () async {
      final log = <String>[];
      final releaseA = Completer<void>();
      YxDefaultAutoBinder<int> createBinder(String name) =>
          YxDefaultAutoBinder<int>(
            entries: [
              YxBinding<int, String>.anonymous(
                provideOutput: (i) => '$name$i',
                initOutput: (_, __) async => log.add('init $name'),
                disposeOutput: (_, __) async {
                  log.add('dispose $name started');
                  await releaseA.future;
                  log.add('dispose $name done');
                },
              ).resolving((i) => i),
            ],
          );
      final binderA = createBinder('a');
      final binderB = createBinder('b');

      binderA.bind<String>(1.toInput());
      await Future<void>.delayed(Duration.zero);
      binderA.unbind<String>(1.toInput());
      binderB.bind<String>(1.toInput());
      await Future<void>.delayed(Duration.zero);

      // B created its output while A is still disposing.
      expect(log, ['init a', 'dispose a started', 'init b']);
      expect(binderB.outputs.readOutputById<String>(1), 'b1');

      releaseA.complete();
      await binderA.dispose();
      await binderB.dispose();
      expect(log, [
        'init a',
        'dispose a started',
        'init b',
        'dispose a done',
        'dispose b started',
        'dispose b done',
      ]);
    });

    group('after dispose', () {
      YxDefaultAutoBinder<int> createBinder() => YxDefaultAutoBinder<int>(
            entries: [
              YxBinding<int, String>.anonymous(
                provideOutput: (i) => 'v$i',
                initOutput: (_, __) async {},
                disposeOutput: (_, __) async {},
              ).resolving((i) => i),
            ],
          );

      test('bind reports a StateError and creates nothing', () async {
        final binder = createBinder();
        await binder.dispose();
        final errors = <Object>[];
        YxOutputId? id = 1;

        runZonedGuarded(
          () => id = binder.bind<String>(1.toInput()),
          (error, _) => errors.add(error),
        );
        // Nothing was counted: unbind has nothing to release.
        binder.unbind<String>(1.toInput());
        await Future<void>.delayed(Duration.zero);

        expect(id, isNull);
        expect(errors, [isA<StateError>()]);
        expect(binder.outputs.readOutputById<String>(1), isNull);
      });

      test('bind while dispose runs reports a StateError', () async {
        final binder = createBinder();
        final disposing = binder.dispose();
        final errors = <Object>[];

        runZonedGuarded(
          () => binder.bind<String>(1.toInput()),
          (error, _) => errors.add(error),
        );
        await disposing;

        expect(errors, [isA<StateError>()]);
      });
    });

    group('reads with a supertype', () {
      // Two entries exclusive per input, like IncomeOrderScope and
      // ActiveOrderScope: even ids get a String, odd ids get an int.
      YxDefaultAutoBinder<int> createBinder() => YxDefaultAutoBinder<int>(
            entries: [
              YxBinding<int, String>.anonymous(
                provideOutput: (i) => 'v$i',
                initOutput: (_, __) async {},
                disposeOutput: (_, __) async {},
              ).resolving((i) => i.isEven ? i : null),
              YxBinding<int, int>.anonymous(
                provideOutput: (i) => i * 10,
                initOutput: (_, __) async {},
                disposeOutput: (_, __) async {},
              ).resolving((i) => i.isOdd ? i : null),
            ],
          );

      test('readOutputById finds the single matching output', () async {
        final binder = createBinder()
          ..bind<String>(2.toInput())
          ..bind<int>(3.toInput());
        await Future<void>.delayed(Duration.zero);

        expect(binder.outputs.readOutputById<Object>(2), 'v2');
        expect(binder.outputs.readOutputById<Object>(3), 30);
        expect(binder.outputs.readOutputById<Object>(4), isNull);
        // Exact entry types still address their own entry.
        expect(binder.outputs.readOutputById<String>(2), 'v2');
        expect(binder.outputs.readOutputById<int>(2), isNull);

        await binder.dispose();
      });

      test('readOutputStreamById follows the matching output', () async {
        final binder = createBinder();
        final events = <Object?>[];
        final sub =
            binder.outputs.readOutputStreamById<Object>(3).listen(events.add);

        binder.bind<int>(3.toInput());
        await Future<void>.delayed(Duration.zero);
        binder.unbind<int>(3.toInput());
        await Future<void>.delayed(Duration.zero);

        expect(events, [30, null]);

        await sub.cancel();
        await binder.dispose();
      });

      test('readOutput by input finds the single matching output', () async {
        final binder = createBinder()
          ..bind<String>(2.toInput())
          ..bind<int>(3.toInput());
        await Future<void>.delayed(Duration.zero);

        expect(binder.outputs.readOutput<Object>(2.toInput()), 'v2');
        expect(binder.outputs.readOutput<Object>(3.toInput()), 30);
        expect(binder.outputs.readOutput<Object>(4.toInput()), isNull);
        // Exact entry types still address their own entry.
        expect(binder.outputs.readOutput<String>(2.toInput()), 'v2');
        expect(binder.outputs.readOutput<int>(2.toInput()), isNull);

        await binder.dispose();
      });

      test('readOutput by input uses the id and scope of each entry', () async {
        // Ids differ from the input and between entries: a read through one
        // shared id would miss the other entry.
        final binder = YxDefaultAutoBinder<int>(
          entries: [
            YxBinding<int, String>.anonymous(
              provideOutput: (i) => 'v$i',
              initOutput: (_, __) async {},
              disposeOutput: (_, __) async {},
            ).resolving((i) => i.isEven ? 'even$i' : null),
            YxBinding<int, int>.anonymous(
              provideOutput: (i) => i * 10,
              initOutput: (_, __) async {},
              disposeOutput: (_, __) async {},
            ).resolving((i) => i.isOdd ? 'odd$i' : null),
          ],
        );
        final scoped = YxBindingInput<int>.scoped(2, scope: 's');
        binder
          ..bind<String>(scoped)
          ..bind<int>(3.toInput());
        await Future<void>.delayed(Duration.zero);

        expect(binder.outputs.readOutput<Object>(scoped), 'v2');
        expect(binder.outputs.readOutput<Object>(2.toInput()), isNull);
        expect(binder.outputs.readOutput<Object>(3.toInput()), 30);

        await binder.dispose();
      });

      test('readOutputStream by input follows the matching output', () async {
        final binder = createBinder();
        final events = <Object?>[];
        final sub = binder.outputs
            .readOutputStream<Object>(3.toInput())
            .listen(events.add);

        binder.bind<int>(3.toInput());
        await Future<void>.delayed(Duration.zero);
        binder.unbind<int>(3.toInput());
        await Future<void>.delayed(Duration.zero);

        expect(events, [30, null]);

        await sub.cancel();
        await binder.dispose();
      });

      test('assert when a supertype matches several outputs under one id',
          () async {
        final binder = YxDefaultAutoBinder<int>(
          entries: [
            YxBinding<int, String>.anonymous(
              provideOutput: (i) => 'v$i',
              initOutput: (_, __) async {},
              disposeOutput: (_, __) async {},
            ).resolving((i) => i),
            YxBinding<int, int>.anonymous(
              provideOutput: (i) => i * 10,
              initOutput: (_, __) async {},
              disposeOutput: (_, __) async {},
            ).resolving((i) => i),
          ],
        )
          ..bind<String>(1.toInput())
          ..bind<int>(1.toInput());
        await Future<void>.delayed(Duration.zero);

        expect(
          () => binder.outputs.readOutputById<Object>(1),
          throwsA(isA<AssertionError>()),
        );
        expect(
          () => binder.outputs.readOutput<Object>(1.toInput()),
          throwsA(isA<AssertionError>()),
        );

        await binder.dispose();
      });
    });

    group('reads by id: exact and supertype', () {
      test('a registered type reads only its own entry', () async {
        final binder = YxDefaultAutoBinder<int>(
          entries: [
            YxBinding<int, _Base>.anonymous(
              provideOutput: (_) => _Base(),
              initOutput: (_, __) async {},
              disposeOutput: (_, __) async {},
            ).resolving((i) => i),
            YxBinding<int, _Child>.anonymous(
              provideOutput: (_) => _Child(),
              initOutput: (_, __) async {},
              disposeOutput: (_, __) async {},
            ).resolving((i) => i),
          ],
        )..bind<_Child>(1.toInput());
        await Future<void>.delayed(Duration.zero);

        expect(binder.outputs.readOutputById<_Child>(1), isA<_Child>());
        // _Base is an entry type: its own cell does not exist, the child's
        // output under the same id is not read instead.
        expect(binder.outputs.readOutputById<_Base>(1), isNull);
        expect(binder.outputs.readOutput<_Base>(1.toInput()), isNull);
        final events = <_Base?>[];
        final sub =
            binder.outputs.readOutputStreamById<_Base>(1).listen(events.add);

        // Still no own cell: an update of another id makes the stream read
        // a snapshot that holds the child's output under id 1.
        binder.bind<_Child>(2.toInput());
        await Future<void>.delayed(Duration.zero);
        expect(events, [null]);

        binder.bind<_Base>(1.toInput());
        await Future<void>.delayed(Duration.zero);
        final own = binder.outputs.readOutputById<_Base>(1);
        expect(
          own,
          isA<_Base>()
              .having((output) => output.runtimeType, 'runtimeType', _Base),
        );
        expect(events, [null, same(own)]);

        await sub.cancel();
        await binder.dispose();
      });

      test('a supertype read respects the scope', () async {
        final binder = YxDefaultAutoBinder<int>(
          entries: [
            YxBinding<int, String>.anonymous(
              provideOutput: (i) => 'v$i',
              initOutput: (_, __) async {},
              disposeOutput: (_, __) async {},
            ).resolving((i) => i),
          ],
        )..bind<String>(YxBindingInput<int>.scoped(1, scope: 's'));
        await Future<void>.delayed(Duration.zero);

        expect(binder.outputs.readOutputById<Object>(1, scope: 's'), 'v1');
        expect(binder.outputs.readOutputById<Object>(1), isNull);

        await binder.dispose();
      });
    });

    group('raw outputs', () {
      test('assert when a supertype matches several types of one input',
          () async {
        final binder = YxDefaultAutoBinder<int>(
          entries: [
            YxBinding<int, String>.anonymous(
              provideOutput: (i) => 'v$i',
              initOutput: (_, __) async {},
              disposeOutput: (_, __) async {},
            ).resolving((i) => i),
            YxBinding<int, int>.anonymous(
              provideOutput: (i) => i * 10,
              initOutput: (_, __) async {},
              disposeOutput: (_, __) async {},
            ).resolving((i) => i),
          ],
        );

        binder
          ..bind<String>(1.toInput())
          ..bind<int>(1.toInput())
          ..bind<int>(2.toInput());
        await Future<void>.delayed(Duration.zero);

        expect(
          () => binder.outputs.readRawOutputs<Object>(),
          throwsA(isA<AssertionError>()),
        );
        // Exact types are unambiguous.
        expect(binder.outputs.readRawOutputs<String>(), {1.toInput(): 'v1'});
        expect(
          binder.outputs.readRawOutputs<int>(),
          {1.toInput(): 10, 2.toInput(): 20},
        );

        await binder.dispose();
      });
    });

    group('shared output id', () {
      test('output lives until the last input that resolves to it unbinds',
          () async {
        final log = Log();
        final binder = YxDefaultAutoBinder<int>(
          entries: [binding(log, provide: (_) => 'shared').resolving((_) => 1)],
        );

        binder
          ..bind<String>(1.toInput())
          ..bind<String>(2.toInput());
        await settle();
        expect(log.provided, [1]);

        binder.unbind<String>(1.toInput());
        await settle();
        expect(log.disposed, isEmpty);
        expect(binder.outputs.readOutput<String>(2.toInput()), 'shared');

        binder.unbind<String>(2.toInput());
        await settle();
        expect(log.disposed, [1]);
        expect(binder.outputs.readOutput<String>(2.toInput()), isNull);

        await binder.dispose();
        expect(log.disposed, [1]);
      });

      test('unbind(old) + bind(new) with the same id keeps the output',
          () async {
        final log = Log();
        final binder = YxDefaultAutoBinder<int>(
          entries: [binding(log).resolving((_) => 'id')],
        );

        binder.bind<String>(1.toInput());
        await settle();
        final before = binder.outputs.readOutputById<String>('id');

        binder
          ..unbind<String>(1.toInput())
          ..bind<String>(2.toInput());
        await settle();

        expect(log.provided, [1]);
        expect(log.disposed, isEmpty);
        expect(binder.outputs.readOutputById<String>('id'), same(before));

        await binder.dispose();
      });

      test('unbind(old) + bind(new) with a different id disposes old first',
          () async {
        final calls = <String>[];
        final binder = YxDefaultAutoBinder<int>(
          entries: [
            YxBinding<int, String>.anonymous(
              provideOutput: (i) {
                calls.add('provide $i');

                return 'v$i';
              },
              initOutput: (_, i) async => calls.add('init $i'),
              disposeOutput: (_, i) async => calls.add('dispose $i'),
            ).resolving((i) => i),
          ],
        );

        binder.bind<String>(1.toInput());
        await settle();
        binder
          ..unbind<String>(1.toInput())
          ..bind<String>(2.toInput());
        await settle();

        expect(
          calls,
          ['provide 1', 'init 1', 'dispose 1', 'provide 2', 'init 2'],
        );
        await binder.dispose();
      });

      test('rebinding before the pending release keeps the output', () async {
        final log = Log();
        final binder = YxDefaultAutoBinder<int>(
          entries: [binding(log).resolving((i) => i)],
        );

        binder.bind<String>(1.toInput());
        await settle();

        binder
          ..unbind<String>(1.toInput())
          ..bind<String>(1.toInput());
        await settle();

        expect(log.provided, [1]);
        expect(log.disposed, isEmpty);
        expect(binder.outputs.readOutput<String>(1.toInput()), 'v1');

        await binder.dispose();
        expect(log.disposed, [1]);
      });

      test('A->B->A swaps with the same id without settling keep output',
          () async {
        final log = Log();
        final binder = YxDefaultAutoBinder<int>(
          entries: [binding(log).resolving((_) => 'id')],
        );
        binder.bind<String>(1.toInput());
        await settle();

        binder
          ..unbind<String>(1.toInput())
          ..bind<String>(2.toInput())
          ..unbind<String>(2.toInput())
          ..bind<String>(1.toInput());
        await settle();

        expect(log.provided, [1]);
        expect(log.disposed, isEmpty);
        expect(binder.outputs.readOutputById<String>('id'), 'v1');

        binder.unbind<String>(1.toInput());
        await settle();
        expect(log.disposed, [1]);
        await binder.dispose();
      });

      test('bind(1), unbind(1), bind(2) creates with input 2', () async {
        final log = Log();
        final binder = YxDefaultAutoBinder<int>(
          entries: [binding(log).resolving((_) => 'id')],
        );

        binder
          ..bind<String>(1.toInput())
          ..unbind<String>(1.toInput())
          ..bind<String>(2.toInput());
        await settle();

        expect(log.provided, [2]);
        expect(binder.outputs.readOutputById<String>('id'), 'v2');
        await binder.dispose();
        expect(log.disposed, [2]);
      });
    });

    group('unbind before output creation', () {
      test('bind and unbind before the creation runs create nothing', () async {
        final log = Log();
        final binder = YxDefaultAutoBinder<int>(
          entries: [binding(log).resolving((i) => i)],
        );

        binder
          ..bind<String>(1.toInput())
          ..unbind<String>(1.toInput());
        await settle();

        expect(log.provided, isEmpty);
        expect(log.inited, isEmpty);
        expect(log.disposed, isEmpty);
        expect(binder.outputs.readOutput<String>(1.toInput()), isNull);
        await binder.dispose();
        expect(log.disposed, isEmpty);
      });
    });

    group('retry after a failed provideOutput', () {
      test('retries provideOutput for a new consumer after a failed provide',
          () async {
        var fail = true;
        final log = Log();
        final binder = YxDefaultAutoBinder<int>(
          entries: [
            binding(
              log,
              provide: (i) {
                if (fail) {
                  throw StateError('provide failed');
                }

                return 'v$i';
              },
            ).resolving((_) => 'id'),
          ],
        );

        final errors = await runCollectingErrors(() async {
          expect(() => binder.bind<String>(1.toInput()), returnsNormally);
          await settle();
        });
        expect(errors, [isA<StateError>()]);
        expect(binder.outputs.readOutputById<String>('id'), isNull);

        fail = false;
        binder.bind<String>(2.toInput());
        await settle();

        expect(binder.outputs.readOutputById<String>('id'), 'v2');
        await binder.dispose();
      });
    });

    group('lifecycle errors', () {
      test('synchronous initOutput throw still publishes and later disposes',
          () async {
        final log = Log();
        final binder = YxDefaultAutoBinder<int>(
          entries: [
            binding(log, init: (_, __) => throw StateError('sync init'))
                .resolving((i) => i),
          ],
        );

        final errors = await runCollectingErrors(() async {
          expect(() => binder.bind<String>(1.toInput()), returnsNormally);
          await settle();
        });

        expect(errors, [isA<StateError>()]);
        expect(binder.outputs.readOutput<String>(1.toInput()), 'v1');

        binder.unbind<String>(1.toInput());
        await settle();
        expect(log.disposed, [1]);
        await binder.dispose();
      });

      test('synchronous disposeOutput throw still removes the output',
          () async {
        final log = Log();
        final binder = YxDefaultAutoBinder<int>(
          entries: [
            binding(log, dispose: (_, __) => throw StateError('sync dispose'))
                .resolving((i) => i),
          ],
        );

        binder.bind<String>(1.toInput());
        await settle();

        final errors = await runCollectingErrors(() async {
          expect(() => binder.unbind<String>(1.toInput()), returnsNormally);
          await settle();
        });

        expect(errors, [isA<StateError>()]);
        expect(binder.outputs.readOutput<String>(1.toInput()), isNull);
        await binder.dispose();
        expect(log.disposed, [1]);
      });

      test('dispose keeps disposing other outputs after a synchronous throw',
          () async {
        final log = Log();
        final binder = YxDefaultAutoBinder<int>(
          entries: [
            binding(
              log,
              dispose: (_, i) =>
                  i == 1 ? throw StateError('sync') : Future<void>.value(),
            ).resolving((i) => i),
          ],
        );

        binder
          ..bind<String>(1.toInput())
          ..bind<String>(2.toInput());
        await settle();

        await expectLater(binder.dispose(), throwsStateError);
        expect(log.disposed, unorderedEquals([1, 2]));
      });

      test('failed init Future still publishes and later disposes', () async {
        final log = Log();
        final binder = YxDefaultAutoBinder<int>(
          entries: [
            binding(log, init: (_, __) async => throw StateError('init'))
                .resolving((i) => i),
          ],
        );

        final errors = await runCollectingErrors(() async {
          expect(() => binder.bind<String>(1.toInput()), returnsNormally);
          await settle();
        });
        expect(errors, [isA<StateError>()]);
        expect(binder.outputs.readOutput<String>(1.toInput()), 'v1');

        binder.unbind<String>(1.toInput());
        await settle();
        expect(log.disposed, [1]);
        await binder.dispose();
      });

      test('failed dispose Future still removes the output', () async {
        final log = Log();
        final binder = YxDefaultAutoBinder<int>(
          entries: [
            binding(log, dispose: (_, __) async => throw StateError('dispose'))
                .resolving((i) => i),
          ],
        );
        binder.bind<String>(1.toInput());
        await settle();

        final errors = await runCollectingErrors(() async {
          expect(() => binder.unbind<String>(1.toInput()), returnsNormally);
          await settle();
        });
        expect(errors, [isA<StateError>()]);
        expect(binder.outputs.readOutput<String>(1.toInput()), isNull);
        await binder.dispose();
        expect(log.disposed, [1]);
      });
    });

    group('resolver errors', () {
      test('resolver error reaches the zone before bind returns', () {
        final errors = <Object>[];
        var errorsAtReturn = -1;

        runZonedGuarded(
          () {
            final binder = YxDefaultAutoBinder<int>(
              entries: [
                binding(Log()).resolving((_) => throw StateError('r')),
              ],
            );

            binder.bind<String>(1.toInput());
            // Synchronously, before any queued task could run.
            errorsAtReturn = errors.length;
          },
          (error, _) => errors.add(error),
        );

        expect(errorsAtReturn, 1);
        expect(errors, [isStateError]);
      });

      test('resolver throw in bind surfaces and keeps bind/unbind balanced',
          () async {
        var fail = true;
        final log = Log();
        final binder = YxDefaultAutoBinder<int>(
          entries: [
            binding(log).resolving((i) => fail ? throw StateError('r') : i),
          ],
        );

        YxOutputId? id = 0;
        final errors = await runCollectingErrors(() async {
          expect(() => id = binder.bind<String>(1.toInput()), returnsNormally);
          await settle();
        });
        expect(id, isNull);
        expect(errors, [isA<StateError>()]);
        expect(log.provided, isEmpty);

        binder.unbind<String>(1.toInput());
        fail = false;
        binder.bind<String>(1.toInput());
        await settle();
        expect(binder.outputs.readOutput<String>(1.toInput()), 'v1');

        binder.unbind<String>(1.toInput());
        await settle();
        expect(log.disposed, [1]);
        await binder.dispose();
      });
    });

    group('removal before dispose completes', () {
      test('rebind during a slow dispose does not see the old output',
          () async {
        final finish = Completer<void>();
        var generation = 0;
        final events = <String?>[];
        final binder = YxDefaultAutoBinder<int>(
          entries: [
            YxBinding<int, String>.anonymous(
              provideOutput: (i) => 'g${++generation}',
              initOutput: (_, __) async {},
              disposeOutput: (o, _) =>
                  o == 'g1' ? finish.future : Future.value(),
            ).resolving((i) => i),
          ],
        );
        final subscription = binder.outputs
            .readOutputStream<String>(1.toInput())
            .listen(events.add);

        binder.bind<String>(1.toInput());
        await settle();
        binder.unbind<String>(1.toInput());
        await settle();

        expect(binder.outputs.readOutput<String>(1.toInput()), isNull);
        binder.bind<String>(1.toInput());
        expect(binder.outputs.readOutput<String>(1.toInput()), isNull);

        finish.complete();
        await settle();
        expect(binder.outputs.readOutput<String>(1.toInput()), 'g2');
        expect(events, ['g1', null, 'g2']);

        await subscription.cancel();
        await binder.dispose();
      });
    });

    group('input equality', () {
      test('creates the output with the latest equal input, not an unbound one',
          () async {
        final provided = <_Payload>[];
        final binder = YxDefaultAutoBinder<_Payload>(
          entries: [
            YxBinding<_Payload, String>.anonymous(
              provideOutput: (input) {
                provided.add(input);

                return input.payload;
              },
              initOutput: (_, __) async {},
              disposeOutput: (_, __) async {},
            ).resolving((input) => input),
          ],
        );
        const old = _Payload(1, 'old');
        const fresh = _Payload(1, 'new');

        binder
          ..bind<String>(old.toInput())
          ..unbind<String>(old.toInput())
          ..bind<String>(fresh.toInput());
        await settle();

        expect(provided, [same(fresh)]);
        expect(binder.outputs.readOutput<String>(fresh.toInput()), 'new');
        await binder.dispose();
      });

      test('IdentityEquality keeps == inputs apart', () async {
        final a = AllEqual(1);
        final b = AllEqual(2);
        final disposed = <int>[];
        final binder = YxDefaultAutoBinder<AllEqual>(
          inputEquality: const IdentityEquality<AllEqual>(),
          entries: [
            YxBinding<AllEqual, String>.anonymous(
              provideOutput: (input) => 'v${input.id}',
              initOutput: (_, __) async {},
              disposeOutput: (_, input) async => disposed.add(input.id),
            ).resolving((input) => input.id),
          ],
        );

        binder
          ..bind<String>(YxBindingInput(a))
          ..bind<String>(YxBindingInput(b));
        await settle();
        expect(
          binder.outputs.readAllOutputs<String>(),
          unorderedEquals(['v1', 'v2']),
        );

        binder.unbind<String>(YxBindingInput(a));
        await settle();
        expect(disposed, [1]);
        expect(
          binder.inputEquality.equals(YxBindingInput(a), YxBindingInput(b)),
          isFalse,
        );
        expect(
          binder.inputEquality.equals(YxBindingInput(a), YxBindingInput(a)),
          isTrue,
        );
        await binder.dispose();
      });
    });

    group('unbind during initialization', () {
      test('disposes once, after init completes', () async {
        final init = Completer<void>();
        final calls = <String>[];
        final binder = YxDefaultAutoBinder<int>(
          entries: [
            YxBinding<int, String>.anonymous(
              provideOutput: (i) => 'v$i',
              initOutput: (_, __) async {
                calls.add('init start');
                await init.future;
                calls.add('init end');
              },
              disposeOutput: (_, __) async => calls.add('dispose'),
            ).resolving((i) => i),
          ],
        );

        binder.bind<String>(1.toInput());
        await settle();
        binder.unbind<String>(1.toInput());
        await settle();
        expect(calls, ['init start']);

        init.complete();
        await settle();
        expect(calls, ['init start', 'init end', 'dispose']);
        expect(binder.outputs.readOutput<String>(1.toInput()), isNull);
        await binder.dispose();
        expect(calls, ['init start', 'init end', 'dispose']);
      });
    });

    group('dispose', () {
      test('auto dispose skips creations that are still queued', () async {
        final log = Log();
        final binder = YxDefaultAutoBinder<int>(
          entries: [binding(log).resolving((i) => i)],
        );

        binder.bind<String>(1.toInput());
        await binder.dispose();

        expect(log.provided, isEmpty);
        expect(log.inited, isEmpty);
        expect(log.disposed, isEmpty);
      });

      test('concurrent dispose calls wait for the same disposal', () async {
        final finish = Completer<void>();
        final binder = YxDefaultAutoBinder<int>(
          entries: [
            binding(Log(), dispose: (_, __) => finish.future)
                .resolving((i) => i),
          ],
        );
        binder.bind<String>(1.toInput());
        await settle();

        var secondDone = false;
        final first = binder.dispose();
        final second = binder.dispose().then((_) => secondDone = true);
        await settle();
        expect(secondDone, isFalse);

        finish.complete();
        await Future.wait([first, second]);
        expect(secondDone, isTrue);
      });

      test('completes while an output stream subscription is paused', () async {
        final log = Log();
        final binder = YxDefaultAutoBinder<int>(
          entries: [binding(log).resolving((i) => i)],
        );
        final subscription = binder.outputs
            .readOutputStream<String>(1.toInput())
            .listen(null)
          ..pause();

        binder.bind<String>(1.toInput());
        await settle();

        await binder.dispose().timeout(const Duration(seconds: 1));
        expect(log.disposed, [1]);
        await subscription.cancel();
      });

      test('disposes an output whose init is still running', () async {
        final log = Log();
        final init = Completer<void>();
        final binder = YxDefaultAutoBinder<int>(
          entries: [
            binding(log, init: (_, __) => init.future).resolving((i) => i),
          ],
        );

        binder.bind<String>(1.toInput());
        await settle();
        final disposing = binder.dispose();
        await settle();
        expect(log.disposed, isEmpty);

        init.complete();
        await disposing;
        expect(log.disposed, [1]);
      });

      test('a second dispose completes without errors', () async {
        final log = Log();
        final binder = YxDefaultAutoBinder<int>(
          entries: [binding(log).resolving((i) => i)],
        );
        binder.bind<String>(1.toInput());
        await settle();

        await binder.dispose();
        await binder.dispose();
        expect(log.disposed, [1]);
      });
    });

    group('output streams', () {
      test('input and id streams emit null when the binder is disposed',
          () async {
        final binder = YxDefaultAutoBinder<int>(
          entries: [binding(Log()).resolving((i) => i)],
        );
        final byInput = <String?>[];
        final byId = <String?>[];
        binder.outputs
            .readOutputStream<String>(1.toInput())
            .listen(byInput.add);
        binder.outputs.readOutputStreamById<String>(1).listen(byId.add);

        binder.bind<String>(1.toInput());
        await settle();
        await binder.dispose();
        await settle();

        expect(byInput, ['v1', null]);
        expect(byId, ['v1', null]);
        expect(binder.outputs.readOutput<String>(1.toInput()), isNull);
      });
    });
  });
}

class _Base {}

class _Child extends _Base {}

/// Equal by [id] only; [payload] is extra data the provider may use.
final class _Payload {
  final int id;
  final String payload;

  const _Payload(this.id, this.payload);

  @override
  bool operator ==(Object other) => other is _Payload && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
