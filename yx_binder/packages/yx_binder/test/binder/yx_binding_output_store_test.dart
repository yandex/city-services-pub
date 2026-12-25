import 'package:collection/collection.dart';
import 'package:test/test.dart';
import 'package:yx_binder/src/binder/yx_binding_input_equality.dart';
import 'package:yx_binder/src/binder/yx_binding_output_store.dart';
import 'package:yx_binder/src/binder/yx_resolver_result.dart';
import 'package:yx_binder/yx_binder.dart';

import '../support/regression_fixtures.dart';

void main() {
  group('YxBindingOutputStore', () {
    group('output streams', () {
      test('an equal but new output is emitted, the same one is not', () async {
        final binding = YxBinding<int, AllEqual>.anonymous(
          provideOutput: AllEqual.new,
          initOutput: (_, __) async {},
          disposeOutput: (_, __) async {},
        );
        final store = YxBindingOutputStore<int>(
          entries: [binding.resolving((i) => i)],
          inputEquality: const YxBindingInputEquality(DefaultEquality()),
        );
        final input = 1.toInput();
        final first = AllEqual(1);
        final second = AllEqual(2);
        final streams = [
          store.readOutputStream<AllEqual>(input),
          store.readOutputStream<Object>(input),
          store.readOutputStreamById<AllEqual>(1),
          store.readOutputStreamById<Object>(1),
        ];
        // Dispose publishes the removal and closes every stream.
        final expectations = [
          for (final stream in streams)
            expectLater(
              stream,
              emitsInOrder([same(first), same(second), isNull, emitsDone]),
            ),
        ];

        void publish(AllEqual output) => store.update({
              YxResolverResult(id: 1, outputType: AllEqual):
                  YxBindingOutputCell(
                output: output,
                binding: binding,
                input: input,
              ),
            });

        publish(first);
        publish(second);
        publish(second);
        await store.dispose();

        await Future.wait(expectations);
      });
    });

    group('snapshots', () {
      test('dispose does not mutate previously returned snapshots', () async {
        final binder = YxDefaultManualBinder<int>(
          entries: [binding(Log()).resolving((i) => i)],
        );
        await binder.addInput(1.toInput());

        final snapshot = binder.outputs.readAllOutputs<String>();
        await binder.dispose();

        expect(snapshot, ['v1']);
      });
    });
  });
}
