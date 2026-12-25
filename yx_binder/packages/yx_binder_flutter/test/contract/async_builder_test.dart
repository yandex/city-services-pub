import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yx_binder/yx_binder.dart';
import 'package:yx_binder_flutter/yx_binder_flutter.dart';

void main() {
  testWidgets('input change during init never displays the old output',
      (tester) async {
    final fixture = _BuilderFixture();
    final oldRelease = fixture.hold(1);
    final newRelease = fixture.hold(2);
    await tester.pumpWidget(fixture.app(1));
    expect(fixture.started, [1]);
    expect(fixture.shown, isEmpty);
    await tester.pumpWidget(fixture.app(2));
    fixture.shown.clear();
    oldRelease.complete();
    await tester.pump();
    await tester.pump();

    expect(fixture.started, [1, 2]);
    expect(fixture.disposed, ['a:1']);
    expect(fixture.shown, isEmpty);
    expect(find.text('placeholder'), findsOneWidget);
    newRelease.complete();
    await fixture.binder.whenIdle();
    await tester.pump();

    expect(find.text('a:2'), findsOneWidget);
    expect(fixture.shown, allOf(isNotEmpty, everyElement('a:2')));
    await tester.pumpWidget(const SizedBox());
    await fixture.binder.whenIdle();
    await fixture.binder.dispose();
    expect(tester.takeException(), isNull);
  });

  testWidgets('unmount during init releases the output without an exception',
      (tester) async {
    final fixture = _BuilderFixture();
    final release = fixture.hold(1);
    await tester.pumpWidget(fixture.app(1));
    expect(fixture.started, [1]);
    await tester.pumpWidget(const SizedBox());
    release.complete();
    await fixture.binder.whenIdle();
    await tester.pump();

    expect(fixture.disposed, ['a:1']);
    expect(fixture.shown, isEmpty);
    expect(fixture.binder.outputs.readAllOutputs<_Output>(), isEmpty);
    expect(tester.takeException(), isNull);
    await fixture.binder.dispose();
  });

  testWidgets('explicit binder change during init keeps the output from B',
      (tester) async {
    final first = _BuilderFixture();
    final second = _BuilderFixture(name: 'b');
    final release = first.hold(1);
    await tester.pumpWidget(first.app(1));
    expect(first.started, [1]);
    await tester.pumpWidget(second.app(1));
    await second.binder.whenIdle();
    await tester.pump();
    expect(find.text('b:1'), findsOneWidget);
    release.complete();
    await first.binder.whenIdle();
    await tester.pump();

    expect(first.disposed, ['a:1']);
    expect(second.shown, allOf(isNotEmpty, everyElement('b:1')));
    expect(find.text('b:1'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await second.binder.whenIdle();
    await first.binder.dispose();
    await second.binder.dispose();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'late events for the previous id cannot replace the current output',
      (tester) async {
    final fixture = _BuilderFixture();
    await tester.pumpWidget(fixture.app(1));
    await fixture.binder.whenIdle();
    await tester.pump();
    expect(find.text('a:1'), findsOneWidget);
    await tester.pumpWidget(fixture.app(2));
    await fixture.binder.whenIdle();
    await tester.pump();
    fixture.shown.clear();
    final oldEvents = <_Output?>[];
    final subscription = fixture.binder.outputs
        .readOutputStreamById<_Output>('id:1')
        .listen((output) => oldEvents.add(output));

    fixture.binder.bind<_Output>(1.toInput());
    await fixture.binder.whenIdle();
    await tester.pump();
    expect(find.text('a:2'), findsOneWidget);
    fixture.binder.unbind<_Output>(1.toInput());
    await fixture.binder.whenIdle();
    await tester.pump();

    expect(oldEvents, [
      isA<_Output>().having((output) => output.label, 'label', 'a:1'),
      isNull,
    ]);
    expect(fixture.shown, everyElement('a:2'));
    expect(find.text('a:2'), findsOneWidget);
    // Not awaited: under fake async a cancel future may never complete.
    subscription.cancel();
    await tester.pumpWidget(const SizedBox());
    await fixture.binder.whenIdle();
    await fixture.binder.dispose();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a second scoped builder reads the ready output in its first frame',
      (tester) async {
    final fixture = _BuilderFixture();
    final placeholders = <String>[];
    final shown = <String>[];
    final input = 1.toScopedInput('x');
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          children: [
            fixture.builder(
              input: input,
              key: const ValueKey('first'),
              placeholders: placeholders,
              shown: shown,
            ),
          ],
        ),
      ),
    );
    await fixture.binder.whenIdle();
    await tester.pump();
    placeholders.clear();
    shown.clear();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          children: [
            fixture.builder(
              input: input,
              key: const ValueKey('first'),
              placeholders: placeholders,
              shown: shown,
            ),
            fixture.builder(
              input: 1.toScopedInput('x'),
              key: const ValueKey('second'),
              placeholders: placeholders,
              shown: shown,
            ),
          ],
        ),
      ),
    );

    expect(placeholders, isEmpty);
    expect(shown, ['first:a:1', 'second:a:1']);
    expect(find.text('a:1'), findsNWidgets(2));
    expect(fixture.started, [1]);
    await tester.pumpWidget(const SizedBox());
    await fixture.binder.whenIdle();
    expect(fixture.disposed, ['a:1']);
    await fixture.binder.dispose();
    expect(tester.takeException(), isNull);
  });
}

final class _Output {
  final String label;

  _Output(this.label);
}

final class _BuilderFixture {
  final String name;
  final _gates = <int, Completer<void>>{};
  final started = <int>[];
  final disposed = <String>[];
  final shown = <String>[];

  _BuilderFixture({this.name = 'a'});

  late final binder = YxDefaultAutoBinder<int>(
    entries: [
      YxBinding<int, _Output>.anonymous(
        provideOutput: (input) => _Output('$name:$input'),
        initOutput: (_, input) async {
          started.add(input);
          final gate = _gates[input];

          if (gate != null) {
            await gate.future;
          }
        },
        disposeOutput: (output, _) async => disposed.add(output.label),
      ).resolving((input) => 'id:$input'),
    ],
  );

  Completer<void> hold(int input) {
    final gate = Completer<void>();
    _gates[input] = gate;

    return gate;
  }

  Widget app(int input) => Directionality(
        textDirection: TextDirection.ltr,
        child: YxAutoBinderBuilder<int, _Output>(
          binder: binder,
          input: input.toInput(),
          placeholder: (_) => const Text('placeholder'),
          builder: (_, output) {
            shown.add(output.label);

            return Text(output.label);
          },
        ),
      );

  Widget builder({
    required YxBindingInput<int> input,
    required ValueKey<String> key,
    required List<String> placeholders,
    required List<String> shown,
  }) =>
      YxAutoBinderBuilder<int, _Output>(
        key: key,
        binder: binder,
        input: input,
        placeholder: (_) {
          placeholders.add(key.value);

          return const Text('placeholder');
        },
        builder: (_, output) {
          shown.add('${key.value}:${output.label}');

          return Text(output.label);
        },
      );
}
