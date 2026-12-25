import 'package:test/test.dart';
import 'package:yx_binder/yx_binder.dart';

void main() {
  group('YxTransformedBindingExtension', () {
    test('transform forwards provideOutput with mapped input', () {
      // Arrange
      final inner = YxBinding<int, String>.anonymous(
        provideOutput: (i) => 'v$i',
        initOutput: (_, __) async {},
        disposeOutput: (_, __) async {},
      );
      final outer = inner.transform<String>((s) => s.length);

      // Act
      final out = outer.provideOutput('abc');

      // Assert
      expect(out, 'v3');
    });

    test('transform forwards initOutput and disposeOutput with mapped input',
        () async {
      // Arrange
      final seenInit = <int>[];
      final seenDispose = <int>[];

      final inner = YxBinding<int, String>.anonymous(
        provideOutput: (_) => 'x',
        initOutput: (output, input) async => seenInit.add(input),
        disposeOutput: (output, input) async => seenDispose.add(input),
      );
      final outer = inner.transform<String>((s) => -s.length);

      // Act
      await outer.initOutput(output: 'x', input: 'hi');
      await outer.disposeOutput(output: 'x', input: 'hi');

      // Assert
      expect(seenInit, [-2]);
      expect(seenDispose, [-2]);
    });
  });
}
