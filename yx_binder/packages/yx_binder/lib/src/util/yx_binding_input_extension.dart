import 'package:yx_binder/src/binding/yx_binding_input.dart';

/// Ergonomic shortcuts for wrapping a value into a [YxBindingInput].
///
/// Allows writing `myValue.toInput()` instead of `YxBindingInput(myValue)`
/// at call sites where the wrapper is otherwise repetitive.
extension YxBindingInputExtension<T extends Object> on T {
  /// Wraps `this` into a shared [YxBindingInput].
  YxBindingInput<T> toInput() => YxBindingInput<T>(this);

  /// Wraps `this` into a [YxBindingInput] scoped by an explicit [scope];
  /// see [YxBindingInput.scoped].
  YxBindingInput<T> toScopedInput(Object scope) =>
      YxBindingInput<T>.scoped(this, scope: scope);
}
