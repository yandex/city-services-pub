import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yx_binder/yx_binder.dart';
import 'package:yx_binder_flutter/yx_binder_flutter.dart';

YxDefaultManualBinder<int> _binder(String prefix) => YxDefaultManualBinder<int>(
      entries: [
        YxBinding<int, String>.anonymous(
          provideOutput: (input) => '$prefix$input',
          initOutput: (_, __) async {},
          disposeOutput: (_, __) async {},
        ).resolving((input) => input),
      ],
    );

Widget _app(Widget child) =>
    Directionality(textDirection: TextDirection.ltr, child: child);

void main() {
  group('YxBinderBuilder', () {
    testWidgets('follows outputs added and removed by the host',
        (tester) async {
      final binder = _binder('a');

      await tester.pumpWidget(
        _app(
          YxBinderBuilder<int, String>(
            binder: binder,
            input: 1.toInput(),
            placeholder: (_) => const Text('placeholder'),
            builder: (_, output) => Text(output),
          ),
        ),
      );
      expect(find.text('placeholder'), findsOneWidget);

      await binder.addInput(1.toInput());
      await tester.pump();
      expect(find.text('a1'), findsOneWidget);

      await binder.removeInput(1.toInput());
      await tester.pump();
      expect(find.text('placeholder'), findsOneWidget);

      await binder.dispose();
    });

    testWidgets('reads a supertype of prioritized entries', (tester) async {
      // Odd inputs get an int, the others fall back to a String.
      final binder = YxDefaultManualBinder<int>(
        entries: [
          YxBinding<int, int>.anonymous(
            provideOutput: (input) => input * 10,
            initOutput: (_, __) async {},
            disposeOutput: (_, __) async {},
          ).resolving((input) => input.isOdd ? input : null),
          YxBinding<int, String>.anonymous(
            provideOutput: (input) => 'v$input',
            initOutput: (_, __) async {},
            disposeOutput: (_, __) async {},
          ).resolving((input) => input),
        ].prioritized(),
      );
      await binder.replaceInputs([1.toInput()]);

      Widget builderFor(int input) => YxBinderBuilder<int, Object>(
            binder: binder,
            input: input.toInput(),
            placeholder: (_) => Text('placeholder $input'),
            builder: (_, output) => Text('$output'),
          );

      await tester.pumpWidget(
        _app(Column(children: [builderFor(1), builderFor(2)])),
      );
      // Initial read: the output already exists for 1, not yet for 2.
      expect(find.text('10'), findsOneWidget);
      expect(find.text('placeholder 2'), findsOneWidget);

      await binder.replaceInputs([2.toInput()]);
      await tester.pump();
      // Stream: 1 is gone, 2 gets the fallback entry's output.
      expect(find.text('placeholder 1'), findsOneWidget);
      expect(find.text('v2'), findsOneWidget);

      await binder.dispose();
    });

    testWidgets('switching from an explicit binder to the provided one',
        (tester) async {
      final explicit = _binder('explicit');
      final provided = _binder('provided');
      await explicit.addInput(1.toInput());
      await provided.addInput(1.toInput());

      Widget build({YxBinder<int>? binder}) => _app(
            YxBinderProvider<int>(
              binder: provided,
              child: YxBinderBuilder<int, String>(
                binder: binder,
                input: 1.toInput(),
                builder: (_, output) => Text(output),
              ),
            ),
          );

      await tester.pumpWidget(build(binder: explicit));
      expect(find.text('explicit1'), findsOneWidget);

      await tester.pumpWidget(build());
      expect(find.text('provided1'), findsOneWidget);

      await explicit.dispose();
      await provided.dispose();
    });

    testWidgets('follows a binder change of the provider', (tester) async {
      final first = _binder('first');
      final second = _binder('second');
      await first.addInput(1.toInput());
      await second.addInput(1.toInput());

      // The same child instance: only didChangeDependencies can notice it.
      final child = YxBinderBuilder<int, String>(
        input: 1.toInput(),
        builder: (_, output) => Text(output),
      );

      Widget build(YxBinder<int> binder) =>
          _app(YxBinderProvider<int>(binder: binder, child: child));

      await tester.pumpWidget(build(first));
      expect(find.text('first1'), findsOneWidget);

      await tester.pumpWidget(build(second));
      expect(find.text('second1'), findsOneWidget);

      await first.dispose();
      await second.dispose();
    });

    testWidgets('mounted builder shows placeholder once the binder is disposed',
        (tester) async {
      final binder = _binder('a');
      await binder.addInput(1.toInput());

      Widget screen() => _app(
            YxBinderBuilder<int, String>(
              binder: binder,
              input: 1.toInput(),
              placeholder: (_) => const Text('placeholder'),
              builder: (_, output) => Text(output),
            ),
          );

      await tester.pumpWidget(screen());
      expect(find.text('a1'), findsOneWidget);

      await binder.dispose();
      await tester.pump();
      await tester.pumpWidget(screen());
      expect(find.text('placeholder'), findsOneWidget);
    });

    testWidgets('a fresh output equal to the shown one replaces it',
        (tester) async {
      final outputs = StreamController<_Equal?>.broadcast();
      final binder = _FakeBinder(_Equal(1), outputs.stream);

      await tester.pumpWidget(
        _app(
          YxBinderBuilder<int, _Equal>(
            binder: binder,
            input: 1.toInput(),
            builder: (_, output) => Text('generation ${output.generation}'),
          ),
        ),
      );
      expect(find.text('generation 1'), findsOneWidget);

      outputs.add(_Equal(2));
      await tester.pump();
      await tester.pump();
      expect(find.text('generation 2'), findsOneWidget);

      await tester.pumpWidget(_app(const SizedBox()));
      await outputs.close();
    });

    testWidgets('switches between inputs that only the binder tells apart',
        (tester) async {
      final a = _Equal(1);
      final b = _Equal(2);
      final binder = YxDefaultManualBinder<_Equal>(
        inputEquality: const IdentityEquality<_Equal>(),
        entries: [
          YxBinding<_Equal, String>.anonymous(
            provideOutput: (input) => 'v${input.generation}',
            initOutput: (_, __) async {},
            disposeOutput: (_, __) async {},
          ).resolving((input) => input.generation),
        ],
      );
      await binder.replaceInputs([YxBindingInput(a), YxBindingInput(b)]);

      Widget screen(_Equal item) => _app(
            YxBinderBuilder<_Equal, String>(
              binder: binder,
              input: YxBindingInput(item),
              builder: (_, output) => Text(output),
            ),
          );

      await tester.pumpWidget(screen(a));
      expect(find.text('v1'), findsOneWidget);
      await tester.pumpWidget(screen(b));
      expect(find.text('v2'), findsOneWidget);

      await tester.pumpWidget(_app(const SizedBox()));
      await binder.dispose();
    });
  });
}

/// All instances are `==`; only identity tells them apart.
final class _Equal {
  final int generation;

  _Equal(this.generation);

  @override
  bool operator ==(Object other) => other is _Equal;

  @override
  int get hashCode => 0;
}

final class _FakeBinder implements YxBinder<int> {
  @override
  final YxBindingOutputReadable<int> outputs;

  _FakeBinder(Object initial, Stream<Object?> stream)
      : outputs = _FakeOutputs(initial, stream);

  @override
  final Equality<YxBindingInput<int>> inputEquality = const DefaultEquality();
}

final class _FakeOutputs implements YxBindingOutputReadable<int> {
  final Object _initial;
  final Stream<Object?> _stream;

  _FakeOutputs(this._initial, this._stream);

  @override
  Output? readOutput<Output extends Object>(YxBindingInput<int> input) =>
      _initial as Output;

  @override
  Stream<Output?> readOutputStream<Output extends Object>(
    YxBindingInput<int> input,
  ) =>
      _stream.cast<Output?>();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}
