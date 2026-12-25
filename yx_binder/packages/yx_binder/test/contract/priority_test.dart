import 'package:test/test.dart';
import 'package:yx_binder/yx_binder.dart';

void main() {
  test('three prioritized entries select only the first match in all 8 masks',
      () async {
    for (var mask = 0; mask < 8; mask++) {
      final fixture = _PriorityFixture(mask);
      final entries = <YxBinderEntry<int>>[
        fixture.entry<String>(index: 0, output: 'a'),
        fixture.entry<int>(index: 1, output: 42),
        fixture.entry<bool>(index: 2, output: true),
      ].prioritized();
      final binder = YxDefaultManualBinder<int>(entries: entries);
      final matches = [
        for (var i = 0; i < 3; i++)
          if (mask & (1 << i) != 0) i,
      ];
      final winner = matches.firstOrNull;
      await binder.addInput(1.toInput());
      await binder.whenIdle();

      expect(
        fixture.created,
        winner == null ? <int>[] : [winner],
        reason: 'mask=$mask',
      );
      expect(
        binder.outputs.readOutputById<String>(1),
        winner == 0 ? 'a' : null,
        reason: 'mask=$mask',
      );
      expect(
        binder.outputs.readOutputById<int>(1),
        winner == 1 ? 42 : null,
        reason: 'mask=$mask',
      );
      expect(
        binder.outputs.readOutputById<bool>(1),
        winner == 2 ? true : null,
        reason: 'mask=$mask',
      );
      for (var i = 0; i < 3; i++) {
        expect(
          entries[i].resolver(1),
          winner == i ? 1 : null,
          reason: 'mask=$mask entry=$i',
        );
      }
      await binder.dispose();
    }
  });
}

final class _PriorityFixture {
  final int mask;
  final created = <int>[];

  _PriorityFixture(this.mask);

  YxBinderEntry<int> entry<T extends Object>({
    required int index,
    required T output,
  }) =>
      YxBinding<int, T>.anonymous(
        provideOutput: (_) {
          created.add(index);

          return output;
        },
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      ).resolving((input) => mask & (1 << index) != 0 ? input : null);
}
