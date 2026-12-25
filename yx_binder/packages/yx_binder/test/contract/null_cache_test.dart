import 'package:test/test.dart';
import 'package:yx_binder/yx_binder.dart';

void main() {
  test('null resolution is cached until the last consumer unbinds', () async {
    var resolutions = 0;
    var creations = 0;
    final binder = YxDefaultAutoBinder<int>(
      entries: [
        YxBinding<int, int>.anonymous(
          provideOutput: (input) {
            creations++;

            return input;
          },
          initOutput: (_, __) async {},
          disposeOutput: (_, __) async {},
        ).resolving((_) {
          resolutions++;

          return null;
        }),
      ],
    );
    expect(binder.bind<int>(1.toInput()), isNull);
    expect(binder.bind<int>(1.toInput()), isNull);
    await binder.whenIdle();
    expect(resolutions, 1);
    binder.unbind<int>(1.toInput());
    await binder.whenIdle();
    expect(resolutions, 1);
    binder.unbind<int>(1.toInput());
    await binder.whenIdle();
    expect(binder.bind<int>(1.toInput()), isNull);
    await binder.whenIdle();

    expect(resolutions, 2);
    expect(creations, 0);
    expect(binder.outputs.readAllOutputs<int>(), isEmpty);
    await binder.dispose();
  });
}
