import 'package:test/test.dart';
import 'package:yx_binder/yx_binder.dart';

void main() {
  group('YxBinderEntry', () {
    group('resolving', () {
      test('keeps the binding, the resolver and the output type', () {
        // Arrange
        final binding = YxBinding<int, String>.anonymous(
          provideOutput: (i) => '$i',
          initOutput: (_, __) async {},
          disposeOutput: (_, __) async {},
        );

        // Act
        final actual = binding.resolving((i) => i.isOdd ? i : null);

        // Assert
        expect(
          actual,
          isA<YxBinderEntry<int>>()
              .having((entry) => entry.binding, 'binding', same(binding))
              .having((entry) => entry.outputType, 'outputType', String)
              .having((entry) => entry.resolver(7), 'resolver(7)', 7)
              .having((entry) => entry.resolver(8), 'resolver(8)', isNull),
        );
      });
    });

    group('resolvingAny', () {
      test('returns the first non-null resolver result', () {
        // Arrange
        final entry = YxBinding<String, int>.anonymous(
          provideOutput: (s) => s.length,
          initOutput: (_, __) async {},
          disposeOutput: (_, __) async {},
        ).resolvingAny([
          (s) => s == 'skip' ? 1 : null,
          (s) => 2,
        ]);

        // Act
        final ids = [entry.resolver('other'), entry.resolver('skip')];

        // Assert
        expect(ids, [2, 1]);
      });

      test('ignores later changes to the resolver list', () {
        // Arrange
        final resolvers = <YxBindingResolver<int>>[(i) => i.isEven ? i : null];
        final entry = YxBinding<int, bool>.anonymous(
          provideOutput: (_) => true,
          initOutput: (_, __) async {},
          disposeOutput: (_, __) async {},
        ).resolvingAny(resolvers);

        // Act
        resolvers.add((i) => i);

        // Assert
        expect(entry.resolver(1), isNull);
      });
    });

    group('prioritized', () {
      test('ignores later changes to the entry list', () {
        // Arrange
        YxBinderEntry<int> entry(YxBindingResolver<int> resolver) =>
            YxBinding<int, bool>.anonymous(
              provideOutput: (_) => true,
              initOutput: (_, __) async {},
              disposeOutput: (_, __) async {},
            ).resolving(resolver);
        final entries = [entry((i) => null), entry((i) => i)];
        final prioritized = entries.prioritized();

        // Act
        entries[0] = entry((i) => i);

        // Assert
        expect(prioritized[1].resolver(1), 1);
      });
    });

    group('withResolver', () {
      test('replaces the resolver and keeps the binding and the output type',
          () {
        // Arrange
        final binding = YxBinding<int, double>.anonymous(
          provideOutput: (_) => 0.0,
          initOutput: (_, __) async {},
          disposeOutput: (_, __) async {},
        );
        final original = binding.resolving((_) => null);

        // Act
        final replaced = original.withResolver((i) => i);

        // Assert
        expect(
          replaced,
          isA<YxBinderEntry<int>>()
              .having((entry) => entry.binding, 'binding', same(binding))
              .having((entry) => entry.outputType, 'outputType', double)
              .having((entry) => entry.resolver(3), 'resolver(3)', 3),
        );
      });
    });
  });
}
