import 'package:test/test.dart';
import 'package:yx_binder/yx_binder.dart';

void main() {
  group('prioritized', () {
    test('higher-priority entry wins when both resolvers would match', () {
      // Arrange
      final high = YxBinding<int, String>.anonymous(
        provideOutput: (i) => 'high:$i',
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      ).resolving((i) => i);

      final low = YxBinding<int, String>.anonymous(
        provideOutput: (i) => 'low:$i',
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      ).resolving((i) => i);

      final entries = [high, low].prioritized();

      // Act
      final ids = [for (final entry in entries) entry.resolver(1)];

      // Assert
      expect(ids, [1, null]);
    });

    test('lower-priority entry matches when higher does not', () {
      // Arrange
      final high = YxBinding<int, String>.anonymous(
        provideOutput: (_) => '',
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      ).resolving((i) => i.isEven ? i : null);

      final low = YxBinding<int, String>.anonymous(
        provideOutput: (_) => '',
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      ).resolving((i) => i);

      final entries = [high, low].prioritized();

      // Act
      final ids = [for (final entry in entries) entry.resolver(3)];

      // Assert
      expect(ids, [null, 3]);
    });
  });

  group('prioritizedOver', () {
    test('returns two-entry prioritized list with correct order', () {
      // Arrange
      final primaryBinding = YxBinding<String, String>.anonymous(
        provideOutput: (s) => s,
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      );
      final fallbackBinding = YxBinding<String, String>.anonymous(
        provideOutput: (_) => 'fb',
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      );
      final primary = primaryBinding.resolving((s) => s.isEmpty ? null : s);
      final fallback = fallbackBinding.resolving((s) => s);

      // Act
      final list = primary.prioritizedOver(fallback);

      // Assert
      expect(list, [
        isA<YxBinderEntry<String>>()
            .having((entry) => entry.binding, 'binding', same(primaryBinding))
            .having((entry) => entry.resolver(''), "resolver('')", isNull)
            .having((entry) => entry.resolver('a'), "resolver('a')", 'a'),
        isA<YxBinderEntry<String>>()
            .having((entry) => entry.binding, 'binding', same(fallbackBinding))
            .having((entry) => entry.resolver(''), "resolver('')", '')
            .having((entry) => entry.resolver('a'), "resolver('a')", isNull),
      ]);
    });
  });
}
