import 'package:test/test.dart';
import 'package:yx_binder/yx_binder.dart';

void main() {
  group('YxBindingInput', () {
    group('equality', () {
      test('ignores the static generic type of the wrapper', () {
        const a = YxBindingInput<int>(1);
        const b = YxBindingInput<num>(1);

        expect(a, equals(b));
        expect(b, equals(a));
        expect(a.hashCode, b.hashCode);
        expect({a, b}, hasLength(1));
        expect({b, a}, hasLength(1));
      });

      test('accepts non-string scope objects compared by identity', () {
        final scopeA = Object();
        final scopeB = Object();

        expect(
          YxBindingInput.scoped(1, scope: scopeA),
          equals(YxBindingInput.scoped(1, scope: scopeA)),
        );
        expect(
          YxBindingInput.scoped(1, scope: scopeA),
          isNot(equals(YxBindingInput.scoped(1, scope: scopeB))),
        );
        expect(
          YxBindingInput.scoped(1, scope: 'name'),
          equals(YxBindingInput.scoped(1, scope: 'name')),
        );
      });
    });
  });
}
