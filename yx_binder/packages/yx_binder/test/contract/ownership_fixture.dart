import 'dart:math';

import 'package:test/test.dart';
import 'package:yx_binder/yx_binder.dart';

final class OwnedOutput {
  final int id;
  var disposals = 0;

  OwnedOutput(this.id);

  @override
  String toString() => 'OwnedOutput(id: $id, disposals: $disposals)';
}

/// Records actual objects; the tests supply the independently maintained owners.
final class OwnershipFixture {
  final int seed;
  final Random _timing;
  final _created = <OwnedOutput>[];
  final _live = <OwnedOutput>{};
  final _overlaps = <String>[];
  var step = -1;

  OwnershipFixture(this.seed) : _timing = Random(seed ^ 0x531);

  String get context => 'seed=$seed step=$step';

  late final entry = YxBinding<int, OwnedOutput>.anonymous(
    provideOutput: (input) {
      final output = OwnedOutput(input ~/ 2);
      final overlaps = _live.any((other) => other.id == output.id);

      if (overlaps) {
        _overlaps.add('$context id=${output.id}');
      }

      _created.add(output);
      _live.add(output);

      return output;
    },
    initOutput: (_, __) => _yield(),
    disposeOutput: (output, _) async {
      await _yield();
      output.disposals++;
      _live.remove(output);
    },
  ).resolving((input) => input ~/ 2);

  Future<void> _yield() async {
    switch (_timing.nextInt(3)) {
      case 0:
        break;
      case 1:
        await Future<void>.value();
      case 2:
        await Future<void>(() {});
    }
  }

  void check({
    required Iterable<int> activeInputs,
    required YxBindingOutputReadable<int> outputs,
  }) {
    final expectedIds = activeInputs.map((input) => input ~/ 2).toSet();
    final published = outputs.readAllOutputs<OwnedOutput>().toList();
    expect(_overlaps, isEmpty, reason: context);
    expect(
      _live.map((output) => output.id),
      unorderedEquals(expectedIds),
      reason: context,
    );
    expect(published, unorderedEquals(_live), reason: context);
    expect(
      published,
      everyElement(
        isA<OwnedOutput>().having((output) => output.disposals, 'disposals', 0),
      ),
      reason: context,
    );
    for (var id = 0; id < 3; id++) {
      expect(
        outputs.readOutputById<OwnedOutput>(id),
        expectedIds.contains(id)
            ? isA<OwnedOutput>().having((output) => output.id, 'id', id)
            : isNull,
        reason: '$context id=$id',
      );
    }
  }

  void checkDisposed() {
    expect(_overlaps, isEmpty, reason: context);
    expect(_live, isEmpty, reason: context);
    expect(
      _created,
      everyElement(
        isA<OwnedOutput>().having((output) => output.disposals, 'disposals', 1),
      ),
      reason: context,
    );
  }
}
