import 'dart:async';

import 'package:test/test.dart';
import 'package:yx_binder/yx_binder.dart';

void main() {
  test('manual FIFO survives a failed init', () async {
    final fixture = _FailingInit();
    final binder = YxDefaultManualBinder<int>(entries: [fixture.entry]);
    final first = binder.addInput(1.toInput());
    final failure = expectLater(first, throwsA(same(fixture.error)));
    final second = binder.addInput(2.toInput());
    final third = binder.removeInput(1.toInput());

    await fixture.started.future;
    expect(fixture.events, ['init 1']);
    expect(binder.outputs.readOutputById<String>(1), isNull);
    fixture.release.complete();
    await failure;
    await second;
    await third;
    await binder.whenIdle();

    expect(fixture.events, ['init 1', 'fail 1', 'init 2', 'dispose 1']);
    expect(binder.outputs.readAllOutputs<String>(), ['output 2']);
    await binder.dispose();
  });

  test('auto FIFO survives a failed init', () async {
    final fixture = _FailingInit();
    final errors = <Object>[];
    List<String>? blockedEvents;
    String? unpublished;
    final binder = await runZonedGuarded(
      () async {
        final binder = YxDefaultAutoBinder<int>(entries: [fixture.entry]);
        binder.bind<String>(3.toInput());
        await binder.whenIdle();
        fixture.events.clear();

        binder.bind<String>(1.toInput());
        binder.bind<String>(2.toInput());
        binder.unbind<String>(3.toInput());
        await fixture.started.future;
        blockedEvents = List.of(fixture.events);
        unpublished = binder.outputs.readOutputById<String>(1);
        fixture.release.complete();
        await binder.whenIdle();

        return binder;
      },
      (error, _) => errors.add(error),
    )!;

    expect(blockedEvents, ['init 1']);
    expect(unpublished, isNull);
    expect(fixture.events, ['init 1', 'fail 1', 'init 2', 'dispose 3']);
    expect(errors, [same(fixture.error)]);
    expect(binder.outputs.readOutputById<String>(1), 'output 1');
    expect(binder.outputs.readOutputById<String>(2), 'output 2');
    expect(binder.outputs.readOutputById<String>(3), isNull);
    await binder.dispose();
  });
}

final class _FailingInit {
  final error = StateError('init failed');
  final started = Completer<void>();
  final release = Completer<void>();
  final events = <String>[];

  late final entry = YxBinding<int, String>.anonymous(
    provideOutput: (input) => 'output $input',
    initOutput: (_, input) async {
      events.add('init $input');

      if (input == 1) {
        started.complete();
        await release.future;
        events.add('fail 1');
        throw error;
      }
    },
    disposeOutput: (_, input) async => events.add('dispose $input'),
  ).resolving((input) => input);
}
