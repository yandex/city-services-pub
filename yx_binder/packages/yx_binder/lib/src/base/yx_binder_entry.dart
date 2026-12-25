import 'package:yx_binder/src/base/yx_binding.dart';
import 'package:yx_binder/src/util/yx_binder_entry_extension.dart';
import 'package:yx_binder/src/util/yx_binding_extension.dart';

/// Function that inspects an [Input] and returns a [YxOutputId] if this
/// input should produce an output, or `null` to skip.
///
/// `YxManualBinder` passes every input to every entry's resolver, so return
/// `null` for inputs this entry does not handle; a throwing resolver is a bug.
///
/// Must be stable for the binder's lifetime: no side effects, no dependence
/// on mutable state (external or of the input), and inputs equal by the
/// binder's `inputEquality` resolve to equal ids (`null` included). Binders
/// cache the result, so with an unstable resolver reads may not match the
/// bound outputs. To turn an output on and off with a flag, bind / add the
/// input only while the flag is on.
typedef YxBindingResolver<Input> = YxOutputId? Function(Input input);

/// Pairs a [YxBindingResolver] with a [YxBinding] and the captured [outputType].
///
/// The binder stores one entry per output type. When an input arrives,
/// [YxBinderEntryExtension.resolveInput] is called to determine whether
/// this entry handles it.
///
/// Create entries via the fluent extensions
/// [YxBindingExtension.resolving] / [YxBindingExtension.resolvingAny] on [YxBinding].
abstract interface class YxBinderEntry<Input> {
  /// Binding that owns output lifecycle for this entry.
  YxBinding<Input, Object> get binding;

  /// The resolver that determines whether [Input] maps to an output id.
  YxBindingResolver<Input> get resolver;

  /// The runtime [Type] of the output this entry produces.
  Type get outputType;
}
