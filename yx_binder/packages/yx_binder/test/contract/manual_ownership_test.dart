import 'dart:math';

import 'package:test/test.dart';
import 'package:yx_binder/yx_binder.dart';

import 'ownership_fixture.dart';

void main() {
  test('manual ownership agrees with an input set for 200 seeds', () async {
    for (var seed = 0; seed < 200; seed++) {
      final random = Random(seed);
      final fixture = OwnershipFixture(seed);
      final binder = YxDefaultManualBinder<int>(entries: [fixture.entry]);
      final inputs = <int>{};
      final pending = <Future<void>>[];
      try {
        for (var step = 0; step < 100; step++) {
          fixture.step = step;
          final input = random.nextInt(6);
          switch (random.nextInt(3)) {
            case 0:
              inputs.add(input);
              pending.add(binder.addInput(input.toInput()));
            case 1:
              inputs.remove(input);
              pending.add(binder.removeInput(input.toInput()));
            case 2:
              final replacement = [
                for (var i = 0; i < random.nextInt(9); i++) random.nextInt(6),
              ];
              inputs
                ..clear()
                ..addAll(replacement);
              pending.add(
                binder.replaceInputs([
                  for (final value in replacement) value.toInput(),
                ]),
              );
          }

          if (random.nextInt(4) == 0) {
            await binder.whenIdle();
            await Future.wait(pending);
            pending.clear();
            fixture.check(activeInputs: inputs, outputs: binder.outputs);
          }
        }
        await binder.whenIdle();
        await Future.wait(pending);
        fixture.check(activeInputs: inputs, outputs: binder.outputs);
      } finally {
        await binder.dispose();
      }
      fixture.checkDisposed();
    }
  });
}
