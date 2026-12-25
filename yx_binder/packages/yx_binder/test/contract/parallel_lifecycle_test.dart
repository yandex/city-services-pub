import 'dart:async';

import 'package:test/test.dart';
import 'package:yx_binder/yx_binder.dart';

void main() {
  test('replaceInputs starts sibling inits before either completes', () async {
    final fixture = _ParallelLifecycle();
    final binder = YxDefaultManualBinder<int>(entries: [fixture.entry]);
    final replacing = binder.replaceInputs([1.toInput(), 2.toInput()]);
    await fixture.initStarted.future;
    // One event-loop turn lets all runnable callbacks start, without a timer.
    await Future<void>(() {});
    try {
      expect(fixture.initializing, unorderedEquals([1, 2]));
      expect(fixture.initialized, isEmpty);
      expect(binder.outputs.readAllOutputs<int>(), isEmpty);
    } finally {
      fixture.initRelease.complete();
      fixture.disposeRelease.complete();
      await replacing;
      await binder.whenIdle();
      await binder.dispose();
    }
  });

  for (final auto in [false, true]) {
    test('${auto ? 'auto' : 'manual'} dispose starts siblings in parallel',
        () async {
      final fixture = _ParallelLifecycle()..initRelease.complete();
      final manual = YxDefaultManualBinder<int>(entries: [fixture.entry]);
      final automatic = YxDefaultAutoBinder<int>(entries: [fixture.entry]);
      final outputs = auto ? automatic.outputs : manual.outputs;

      if (auto) {
        automatic.bind<int>(1.toInput());
        automatic.bind<int>(2.toInput());
        await automatic.whenIdle();
      } else {
        await manual.replaceInputs([1.toInput(), 2.toInput()]);
        await manual.whenIdle();
      }

      expect(outputs.readAllOutputs<int>(), unorderedEquals([1, 2]));
      final disposing = auto ? automatic.dispose() : manual.dispose();
      await fixture.disposeStarted.future;
      await Future<void>(() {});
      try {
        expect(fixture.disposing, unorderedEquals([1, 2]));
        expect(fixture.disposed, isEmpty);
        expect(outputs.readAllOutputs<int>(), isEmpty);
      } finally {
        fixture.disposeRelease.complete();
        await disposing;
        await automatic.dispose();
        await manual.dispose();
      }
    });
  }
}

final class _ParallelLifecycle {
  final initStarted = Completer<void>();
  final disposeStarted = Completer<void>();
  final initRelease = Completer<void>();
  final disposeRelease = Completer<void>();
  final initializing = <int>[];
  final initialized = <int>[];
  final disposing = <int>[];
  final disposed = <int>[];

  late final entry = YxBinding<int, int>.anonymous(
    provideOutput: (input) => input,
    initOutput: (_, input) async {
      initializing.add(input);

      if (!initStarted.isCompleted) {
        initStarted.complete();
      }

      await initRelease.future;
      initialized.add(input);
    },
    disposeOutput: (_, input) async {
      disposing.add(input);

      if (!disposeStarted.isCompleted) {
        disposeStarted.complete();
      }

      await disposeRelease.future;
      disposed.add(input);
    },
  ).resolving((input) => input);
}
