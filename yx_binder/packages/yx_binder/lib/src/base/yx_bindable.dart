import 'package:yx_binder/src/base/yx_binding.dart';
import 'package:yx_binder/src/binding/yx_binding_input.dart';

/// Consumer-driven contract for declaring interest in outputs.
abstract interface class YxBindable<Input> {
  /// Declares that a consumer is interested in [Output] for [input].
  ///
  /// Returns the [YxOutputId] that [input] resolved to on its first bind, or
  /// `null` if it resolved to none; it stays the same until the last
  /// matching [unbind]. Read the bound output by this id and `input.scope`.
  YxOutputId? bind<Output extends Object>(YxBindingInput<Input> input);

  /// Declares that a consumer is no longer interested in [Output] for [input].
  void unbind<Output extends Object>(YxBindingInput<Input> input);
}
