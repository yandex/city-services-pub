import 'dart:math';

import 'package:test/test.dart';
import 'package:yx_binder/yx_binder.dart';

import 'ownership_fixture.dart';

void main() {
  test('auto ownership agrees with consumer counts for 200 seeds', () async {
    for (var seed = 0; seed < 200; seed++) {
      final random = Random(seed);
      final fixture = OwnershipFixture(seed);
      final binder = YxDefaultAutoBinder<int>(entries: [fixture.entry]);
      final consumers = List.filled(6, 0);
      try {
        for (var step = 0; step < 100; step++) {
          fixture.step = step;
          final input = random.nextInt(6);

          if (random.nextBool()) {
            consumers[input]++;
            expect(
              binder.bind<OwnedOutput>(input.toInput()),
              input ~/ 2,
              reason: fixture.context,
            );
          } else {
            if (consumers[input] > 0) {
              consumers[input]--;
            }

            binder.unbind<OwnedOutput>(input.toInput());
          }

          if (random.nextInt(4) == 0) {
            await binder.whenIdle();
            fixture.check(
              activeInputs: [
                for (var i = 0; i < 6; i++)
                  if (consumers[i] > 0) i,
              ],
              outputs: binder.outputs,
            );
          }
        }
        await binder.whenIdle();
        fixture.check(
          activeInputs: [
            for (var i = 0; i < 6; i++)
              if (consumers[i] > 0) i,
          ],
          outputs: binder.outputs,
        );
      } finally {
        await binder.dispose();
      }
      fixture.checkDisposed();
    }
  });
}
