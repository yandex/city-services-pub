import 'package:test/test.dart';
import 'package:yx_binder/yx_binder.dart';

import '../support/regression_fixtures.dart';

void main() {
  group('YxAutoBinder and YxManualBinder', () {
    group('dispose', () {
      test('repeated dispose calls share one disposal and the same error',
          () async {
        final error = StateError('dispose');
        final manualLog = Log();
        final autoLog = Log();
        final manual = YxDefaultManualBinder<int>(
          entries: [
            binding(manualLog, dispose: (_, __) => throw error)
                .resolving((i) => i),
          ],
        );
        final auto = YxDefaultAutoBinder<int>(
          entries: [
            binding(autoLog, dispose: (_, __) => throw error)
                .resolving((i) => i),
          ],
        );
        await manual.addInput(1.toInput());
        auto.bind<String>(1.toInput());
        await settle();

        await Future.wait([
          expectLater(manual.dispose(), throwsA(same(error))),
          expectLater(auto.dispose(), throwsA(same(error))),
          expectLater(manual.dispose(), throwsA(same(error))),
          expectLater(auto.dispose(), throwsA(same(error))),
        ]);
        await expectLater(manual.dispose(), throwsA(same(error)));
        await expectLater(auto.dispose(), throwsA(same(error)));

        expect(manualLog.disposed, [1]);
        expect(autoLog.disposed, [1]);
        expect(manual.outputs.readAllOutputs<String>(), isEmpty);
        expect(auto.outputs.readAllOutputs<String>(), isEmpty);
      });
    });
  });
}
