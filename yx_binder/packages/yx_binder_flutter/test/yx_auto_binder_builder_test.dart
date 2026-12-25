import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yx_binder/yx_binder.dart';
import 'package:yx_binder_flutter/yx_binder_flutter.dart';

final class _Resource {
  final int value;
  var disposed = false;

  _Resource(this.value);
}

/// All instances are `==`; only the binder's equality tells them apart.
final class _Item {
  final int id;

  _Item(this.id);

  @override
  bool operator ==(Object other) => other is _Item;

  @override
  int get hashCode => 0;
}

/// Equal by [id] only: a fresh instance equals a disposed one.
final class _EqualById {
  final int id;
  final int generation;
  var disposed = false;

  _EqualById(this.id, this.generation);

  @override
  bool operator ==(Object other) => other is _EqualById && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

final class _Harness {
  final provided = <int>[];
  final disposed = <int>[];

  /// Ordered lifecycle calls: `provide 1`, `init 1`, `dispose 1`.
  final calls = <String>[];
  late final YxDefaultAutoBinder<int> binder;

  _Harness({YxOutputId? Function(int input)? resolve}) {
    binder = YxDefaultAutoBinder<int>(
      entries: [
        YxBinding<int, _Resource>.anonymous(
          provideOutput: (input) {
            provided.add(input);
            calls.add('provide $input');

            return _Resource(input);
          },
          initOutput: (_, input) async => calls.add('init $input'),
          disposeOutput: (output, input) async {
            output.disposed = true;
            disposed.add(input);
            calls.add('dispose $input');
          },
        ).resolving(resolve ?? (input) => input),
      ],
    );
  }
}

Widget _app(Widget child) =>
    Directionality(textDirection: TextDirection.ltr, child: child);

Future<void> _flush(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

void main() {
  group('YxAutoBinderBuilder', () {
    testWidgets('shows placeholder, then output; unmount disposes it',
        (tester) async {
      final harness = _Harness();

      await tester.pumpWidget(
        _app(
          YxAutoBinderBuilder<int, _Resource>(
            binder: harness.binder,
            input: 1.toInput(),
            placeholder: (_) => const Text('placeholder'),
            builder: (_, output) => Text('value ${output.value}'),
          ),
        ),
      );
      expect(find.text('placeholder'), findsOneWidget);

      await _flush(tester);
      expect(find.text('value 1'), findsOneWidget);

      await tester.pumpWidget(_app(const SizedBox()));
      await _flush(tester);
      expect(harness.disposed, [1]);

      await harness.binder.dispose();
    });

    testWidgets('unique builders with the same value get separate outputs',
        (tester) async {
      final harness = _Harness();

      await tester.pumpWidget(
        _app(
          Column(
            children: [
              for (var i = 0; i < 2; i++)
                YxAutoBinderBuilder<int, _Resource>.unique(
                  binder: harness.binder,
                  value: 7,
                  builder: (_, output) => Text('value ${output.value}'),
                ),
            ],
          ),
        ),
      );
      await _flush(tester);

      expect(harness.provided, [7, 7]);
      final scopes = harness.binder.outputs
          .readRawOutputs<_Resource>()
          .keys
          .map((input) => input.scope)
          .toList();
      expect(scopes, hasLength(2));
      expect(scopes, everyElement(allOf(isNotNull, isNot(isA<String>()))));
      expect(scopes.first, isNot(same(scopes.last)));
      // Told apart in logs, too.
      expect('${scopes.first}', isNot(equals('${scopes.last}')));

      await tester.pumpWidget(_app(const SizedBox()));
      await _flush(tester);
      expect(harness.disposed, [7, 7]);
      await harness.binder.dispose();
    });

    testWidgets('new input resolving to the same output keeps it',
        (tester) async {
      // 10 and 11 describe the same entity (id = value ~/ 10).
      final harness = _Harness(resolve: (input) => input ~/ 10);
      final frames = <String>[];

      Widget build(int value) => _app(
            YxAutoBinderBuilder<int, _Resource>(
              binder: harness.binder,
              input: value.toInput(),
              placeholder: (_) {
                frames.add('placeholder');

                return const SizedBox();
              },
              builder: (_, output) {
                frames.add('${output.value} disposed=${output.disposed}');

                return const SizedBox();
              },
            ),
          );

      await tester.pumpWidget(build(10));
      await _flush(tester);
      frames.clear();

      await tester.pumpWidget(build(11));
      await _flush(tester);

      expect(harness.provided, [10]);
      expect(harness.calls.where((call) => call.startsWith('init')), [
        'init 10',
      ]);
      expect(harness.disposed, isEmpty);
      expect(frames, allOf(isNotEmpty, everyElement('10 disposed=false')));

      await tester.pumpWidget(_app(const SizedBox()));
      await _flush(tester);
      expect(harness.disposed, [10]);
      await harness.binder.dispose();
    });

    testWidgets('a bound builder never loses its output to other consumers',
        (tester) async {
      // 10..19 describe the same entity (id = value ~/ 10).
      final harness = _Harness(resolve: (input) => input ~/ 10);
      final frames = <String>[];

      Widget keeper() => YxAutoBinderBuilder<int, _Resource>(
            key: const ValueKey('keeper'),
            binder: harness.binder,
            input: 10.toInput(),
            placeholder: (_) {
              frames.add('placeholder');

              return const SizedBox();
            },
            builder: (_, output) {
              frames.add('${output.value} disposed=${output.disposed}');

              return const SizedBox();
            },
          );

      Widget other(int value) => YxAutoBinderBuilder<int, _Resource>(
            key: ValueKey(value),
            binder: harness.binder,
            input: value.toInput(),
            builder: (_, __) => const SizedBox(),
          );

      Widget build(List<Widget> others) =>
          _app(Column(children: [keeper(), ...others]));

      await tester.pumpWidget(build([other(10)]));
      await _flush(tester);
      frames.clear();

      // Another builder of the same input, then of another input resolving
      // to the same output, come and go; the keeper stays bound.
      await tester.pumpWidget(build([]));
      await _flush(tester);
      await tester.pumpWidget(build([other(11)]));
      await _flush(tester);
      await tester.pumpWidget(build([]));
      await _flush(tester);
      await tester.pumpWidget(build([other(10), other(12)]));
      await _flush(tester);
      await tester.pumpWidget(build([]));
      await _flush(tester);

      expect(harness.provided, [10]);
      expect(harness.calls.where((call) => call.startsWith('init')), [
        'init 10',
      ]);
      expect(harness.disposed, isEmpty);
      expect(frames, allOf(isNotEmpty, everyElement('10 disposed=false')));

      await tester.pumpWidget(_app(const SizedBox()));
      await _flush(tester);
      expect(harness.disposed, [10]);
      await harness.binder.dispose();
    });

    testWidgets('new input resolving to another output disposes the old one',
        (tester) async {
      final harness = _Harness();

      Widget build(int value) => _app(
            YxAutoBinderBuilder<int, _Resource>(
              binder: harness.binder,
              input: value.toInput(),
              builder: (_, output) => Text('value ${output.value}'),
            ),
          );

      await tester.pumpWidget(build(1));
      await _flush(tester);
      await tester.pumpWidget(build(2));
      await _flush(tester);

      expect(harness.calls, [
        'provide 1',
        'init 1',
        'dispose 1',
        'provide 2',
        'init 2',
      ]);
      expect(find.text('value 2'), findsOneWidget);

      await tester.pumpWidget(_app(const SizedBox()));
      await _flush(tester);
      await harness.binder.dispose();
    });

    testWidgets('an input with no output shows the placeholder',
        (tester) async {
      final harness = _Harness(resolve: (input) => input == 1 ? null : input);

      Widget build(int value) => _app(
            YxAutoBinderBuilder<int, _Resource>(
              binder: harness.binder,
              input: value.toInput(),
              placeholder: (_) => const Text('none'),
              builder: (_, output) => Text('value ${output.value}'),
            ),
          );

      await tester.pumpWidget(build(1));
      await _flush(tester);
      expect(find.text('none'), findsOneWidget);

      await tester.pumpWidget(build(2));
      await _flush(tester);
      expect(find.text('value 2'), findsOneWidget);

      await tester.pumpWidget(build(1));
      await _flush(tester);
      expect(find.text('none'), findsOneWidget);
      expect(harness.calls, ['provide 2', 'init 2', 'dispose 2']);

      await tester.pumpWidget(_app(const SizedBox()));
      await _flush(tester);
      await harness.binder.dispose();
    });

    testWidgets('switching from an explicit binder to the provided one rebinds',
        (tester) async {
      final explicit = _Harness();
      final provided = _Harness();

      Widget build({YxAutoBinder<int>? binder}) => _app(
            YxAutoBinderProvider<int>(
              binder: provided.binder,
              child: YxAutoBinderBuilder<int, _Resource>(
                binder: binder,
                input: 1.toInput(),
                builder: (_, output) => Text('value ${output.value}'),
              ),
            ),
          );

      await tester.pumpWidget(build(binder: explicit.binder));
      await _flush(tester);
      expect(explicit.provided, [1]);

      await tester.pumpWidget(build());
      await _flush(tester);

      expect(explicit.disposed, [1]);
      expect(provided.provided, [1]);
      expect(find.text('value 1'), findsOneWidget);

      await tester.pumpWidget(_app(const SizedBox()));
      await _flush(tester);
      expect(provided.disposed, [1]);
      await explicit.binder.dispose();
      await provided.binder.dispose();
    });

    testWidgets('follows a binder change of the provider', (tester) async {
      final first = _Harness();
      final second = _Harness();

      // The same child instance: only didChangeDependencies can notice the
      // new binder, didUpdateWidget is not called for it.
      final child = YxAutoBinderBuilder<int, _Resource>(
        input: 1.toInput(),
        builder: (_, output) => Text('value ${output.value}'),
      );

      Widget build(YxAutoBinder<int> binder) => _app(
            YxAutoBinderProvider<int>(binder: binder, child: child),
          );

      await tester.pumpWidget(build(first.binder));
      await _flush(tester);
      await tester.pumpWidget(build(second.binder));
      await _flush(tester);

      expect(first.disposed, [1]);
      expect(second.provided, [1]);
      expect(find.text('value 1'), findsOneWidget);

      await tester.pumpWidget(_app(const SizedBox()));
      await _flush(tester);
      await first.binder.dispose();
      await second.binder.dispose();
    });

    testWidgets('unique: same value keeps the output, new value replaces it',
        (tester) async {
      final harness = _Harness();

      Widget build(int value) => _app(
            YxAutoBinderBuilder<int, _Resource>.unique(
              binder: harness.binder,
              value: value,
              builder: (_, output) => Text('value ${output.value}'),
            ),
          );

      await tester.pumpWidget(build(1));
      await _flush(tester);
      await tester.pumpWidget(build(1));
      await _flush(tester);
      expect(harness.calls, ['provide 1', 'init 1']);

      await tester.pumpWidget(build(2));
      await _flush(tester);
      expect(harness.calls, [
        'provide 1',
        'init 1',
        'dispose 1',
        'provide 2',
        'init 2',
      ]);
      expect(find.text('value 2'), findsOneWidget);

      await tester.pumpWidget(_app(const SizedBox()));
      await _flush(tester);
      await harness.binder.dispose();
    });

    testWidgets('placeholder is not built while the output is available',
        (tester) async {
      final harness = _Harness();
      var placeholderBuilds = 0;

      Widget build(String label) => _app(
            YxAutoBinderBuilder<int, _Resource>(
              binder: harness.binder,
              input: 1.toInput(),
              placeholder: (_) {
                placeholderBuilds++;

                return const SizedBox();
              },
              builder: (_, output) => Text('$label ${output.value}'),
            ),
          );

      await tester.pumpWidget(build('a'));
      await _flush(tester);
      final before = placeholderBuilds;

      await tester.pumpWidget(build('b'));
      expect(find.text('b 1'), findsOneWidget);
      expect(placeholderBuilds, before);

      await tester.pumpWidget(_app(const SizedBox()));
      await _flush(tester);
      await harness.binder.dispose();
    });

    group('no placeholder while the output is alive', () {
      Widget builderFor(
        _Harness harness, {
        required void Function() onPlaceholder,
        Key? key,
      }) =>
          YxAutoBinderBuilder<int, _Resource>(
            key: key,
            binder: harness.binder,
            input: 1.toInput(),
            placeholder: (_) {
              onPlaceholder();

              return const Text('placeholder');
            },
            builder: (_, output) => Text('value ${output.value}'),
          );

      testWidgets('an unmounting builder never builds the placeholder',
          (tester) async {
        final harness = _Harness();
        var placeholderBuilds = 0;
        await tester.pumpWidget(
          _app(builderFor(harness, onPlaceholder: () => placeholderBuilds++)),
        );
        await _flush(tester);
        final before = placeholderBuilds;

        await tester.pumpWidget(_app(const SizedBox()));
        await _flush(tester);

        expect(placeholderBuilds, before);
        expect(harness.disposed, [1]);
        expect(tester.takeException(), isNull);
        await harness.binder.dispose();
      });

      testWidgets('a builder recreated in the same frame keeps the output',
          (tester) async {
        final harness = _Harness();
        var placeholderBuilds = 0;
        await tester.pumpWidget(
          _app(
            builderFor(
              harness,
              key: const ValueKey('a'),
              onPlaceholder: () => placeholderBuilds++,
            ),
          ),
        );
        await _flush(tester);
        final before = placeholderBuilds;

        // A new key: Flutter creates a new State in this frame and disposes
        // the old one at its end.
        await tester.pumpWidget(
          _app(
            builderFor(
              harness,
              key: const ValueKey('b'),
              onPlaceholder: () => placeholderBuilds++,
            ),
          ),
        );

        expect(find.text('value 1'), findsOneWidget);
        await _flush(tester);

        expect(placeholderBuilds, before);
        expect(harness.provided, [1]);
        expect(harness.disposed, isEmpty);
        await tester.pumpWidget(_app(const SizedBox()));
        await _flush(tester);
        await harness.binder.dispose();
      });

      testWidgets('unmounting one of two builders keeps the other on output',
          (tester) async {
        final harness = _Harness();
        var placeholderBuilds = 0;

        Widget column({required bool both}) => _app(
              Column(
                children: [
                  builderFor(
                    harness,
                    key: const ValueKey('stays'),
                    onPlaceholder: () => placeholderBuilds++,
                  ),
                  if (both)
                    builderFor(
                      harness,
                      key: const ValueKey('leaves'),
                      onPlaceholder: () => placeholderBuilds++,
                    ),
                ],
              ),
            );

        await tester.pumpWidget(column(both: true));
        await _flush(tester);
        final before = placeholderBuilds;

        await tester.pumpWidget(column(both: false));
        await _flush(tester);

        expect(find.text('value 1'), findsOneWidget);
        expect(placeholderBuilds, before);
        expect(harness.disposed, isEmpty);
        await tester.pumpWidget(_app(const SizedBox()));
        await _flush(tester);
        await harness.binder.dispose();
      });
    });

    testWidgets('rebind during a slow dispose ends on the fresh instance',
        (tester) async {
      final finishDispose = Completer<void>();
      var generation = 0;
      final binder = YxDefaultAutoBinder<int>(
        entries: [
          YxBinding<int, _EqualById>.anonymous(
            provideOutput: (id) => _EqualById(id, ++generation),
            initOutput: (_, __) async {},
            disposeOutput: (output, _) async {
              output.disposed = true;
              if (output.generation == 1) {
                await finishDispose.future;
              }
            },
          ).resolving((id) => id),
        ],
      );

      Widget screen() => _app(
            YxAutoBinderBuilder<int, _EqualById>(
              binder: binder,
              input: 1.toInput(),
              placeholder: (_) => const Text('placeholder'),
              builder: (_, output) =>
                  Text('${output.generation}:${output.disposed}'),
            ),
          );

      await tester.pumpWidget(screen());
      await _flush(tester);
      expect(find.text('1:false'), findsOneWidget);

      await tester.pumpWidget(_app(const SizedBox()));
      await _flush(tester);

      await tester.pumpWidget(screen());
      await _flush(tester);
      // The old output is being disposed: never show it, and do not start
      // the new one before the old dispose completes.
      expect(find.text('1:true'), findsNothing);
      expect(find.text('placeholder'), findsOneWidget);
      expect(generation, 1);

      finishDispose.complete();
      await _flush(tester);
      await _flush(tester);

      expect(find.text('2:false'), findsOneWidget);

      await tester.pumpWidget(_app(const SizedBox()));
      await _flush(tester);
      await binder.dispose();
    });

    testWidgets('mounted builder keeps its output once the binder is disposed',
        (tester) async {
      final finish = Completer<void>();
      final binder = YxDefaultAutoBinder<int>(
        entries: [
          YxBinding<int, _Resource>.anonymous(
            provideOutput: _Resource.new,
            initOutput: (_, __) async {},
            disposeOutput: (output, _) {
              output.disposed = true;

              return finish.future;
            },
          ).resolving((input) => input),
        ],
      );

      Widget screen() => _app(
            YxAutoBinderBuilder<int, _Resource>(
              binder: binder,
              input: 1.toInput(),
              placeholder: (_) => const Text('placeholder'),
              builder: (_, output) => Text('disposed=${output.disposed}'),
            ),
          );

      await tester.pumpWidget(screen());
      await _flush(tester);
      expect(find.text('disposed=false'), findsOneWidget);

      final disposing = binder.dispose();
      await _flush(tester);
      await tester.pumpWidget(screen());

      expect(find.text('disposed=true'), findsOneWidget);
      expect(find.text('placeholder'), findsNothing);

      finish.complete();
      await disposing;
      await tester.pumpWidget(_app(const SizedBox()));
    });

    testWidgets('a fresh output equal to the shown one replaces it',
        (tester) async {
      final binder = _FakeAutoBinder(_EqualById(1, 1));

      await tester.pumpWidget(
        _app(
          YxAutoBinderBuilder<int, _EqualById>(
            binder: binder,
            input: 1.toInput(),
            builder: (_, output) => Text('generation ${output.generation}'),
          ),
        ),
      );
      expect(find.text('generation 1'), findsOneWidget);

      binder.emit(_EqualById(1, 2));
      await _flush(tester);
      expect(find.text('generation 2'), findsOneWidget);

      await tester.pumpWidget(_app(const SizedBox()));
      await binder.close();
    });

    testWidgets('switches between inputs that only the binder tells apart',
        (tester) async {
      final calls = <String>[];
      final binder = YxDefaultAutoBinder<_Item>(
        inputEquality: const IdentityEquality<_Item>(),
        entries: [
          YxBinding<_Item, String>.anonymous(
            provideOutput: (input) => 'v${input.id}',
            initOutput: (_, input) async => calls.add('init ${input.id}'),
            disposeOutput: (_, input) async => calls.add('dispose ${input.id}'),
          ).resolving((input) => input.id),
        ],
      );
      final a = _Item(1);
      final b = _Item(2);

      Widget screen(_Item item, {bool unique = false}) => _app(
            unique
                ? YxAutoBinderBuilder<_Item, String>.unique(
                    binder: binder,
                    value: item,
                    builder: (_, output) => Text(output),
                  )
                : YxAutoBinderBuilder<_Item, String>(
                    binder: binder,
                    input: YxBindingInput(item),
                    builder: (_, output) => Text(output),
                  ),
          );

      await tester.pumpWidget(screen(a));
      await _flush(tester);
      await tester.pumpWidget(screen(b));
      await _flush(tester);
      expect(find.text('v2'), findsOneWidget);
      expect(calls, ['init 1', 'dispose 1', 'init 2']);

      await tester.pumpWidget(_app(const SizedBox()));
      await _flush(tester);
      calls.clear();

      await tester.pumpWidget(screen(a, unique: true));
      await _flush(tester);
      await tester.pumpWidget(screen(b, unique: true));
      await _flush(tester);
      expect(find.text('v2'), findsOneWidget);
      expect(calls, ['init 1', 'dispose 1', 'init 2']);

      await tester.pumpWidget(_app(const SizedBox()));
      await _flush(tester);
      await binder.dispose();
    });
  });
}

/// Minimal [YxAutoBinder] whose output stream is driven by the test.
final class _FakeAutoBinder implements YxAutoBinder<int> {
  final _FakeOutputs _outputs;

  _FakeAutoBinder(Object initial) : _outputs = _FakeOutputs(initial);

  @override
  YxBindingOutputReadable<int> get outputs => _outputs;

  @override
  YxOutputId? bind<Output extends Object>(YxBindingInput<int> input) =>
      input.value;

  @override
  void unbind<Output extends Object>(YxBindingInput<int> input) {}

  @override
  final Equality<YxBindingInput<int>> inputEquality = const DefaultEquality();

  void emit(Object output) => _outputs.emit(output);

  Future<void> close() => _outputs.close();
}

final class _FakeOutputs implements YxBindingOutputReadable<int> {
  final _controller = StreamController<Object?>.broadcast();
  Object? _current;

  _FakeOutputs(this._current);

  void emit(Object output) {
    _current = output;
    _controller.add(output);
  }

  Future<void> close() => _controller.close();

  // The builder must read by the id from bind, never via the resolver.
  @override
  Output? readOutput<Output extends Object>(YxBindingInput<int> input) =>
      throw UnimplementedError('readOutput');

  @override
  Stream<Output?> readOutputStream<Output extends Object>(
    YxBindingInput<int> input,
  ) =>
      throw UnimplementedError('readOutputStream');

  @override
  Output? readOutputById<Output extends Object>(
    YxOutputId id, {
    Object? scope,
  }) =>
      _current as Output?;

  @override
  Stream<Output?> readOutputStreamById<Output extends Object>(
    YxOutputId id, {
    Object? scope,
  }) =>
      _controller.stream.cast<Output?>();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}
