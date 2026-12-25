import 'dart:async';

import 'package:test/test.dart';
import 'package:yx_binder/yx_binder.dart';

void main() {
  test('replaceInputs reads its collection when the queued operation starts',
      () async {
    final started = Completer<void>();
    final release = Completer<void>();
    final binder = YxDefaultManualBinder<int>(
      entries: [
        YxBinding<int, int>.anonymous(
          provideOutput: (input) => input,
          initOutput: (_, input) async {
            if (input == 0) {
              started.complete();
              await release.future;
            }
          },
          disposeOutput: (_, __) async {},
        ).resolving((input) => input),
      ],
    );
    final blocking = binder.addInput(0.toInput());
    await started.future;
    final inputs = [1.toInput()];
    final replacing = binder.replaceInputs(inputs);
    inputs
      ..clear()
      ..addAll([2.toInput(), 3.toInput()]);
    release.complete();
    await blocking;
    await replacing;
    await binder.whenIdle();

    expect(binder.outputs.readAllOutputs<int>(), unorderedEquals([2, 3]));
    await binder.dispose();
  });
}
