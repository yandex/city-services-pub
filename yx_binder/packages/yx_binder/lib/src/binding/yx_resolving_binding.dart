import 'package:yx_binder/src/base/yx_binder_entry.dart';
import 'package:yx_binder/src/base/yx_binding.dart';

/// A [YxBinding] that carries its own resolver and can be used directly as a
/// [YxBinderEntry] — no separate `.resolving(...)` wrapper required.
///
/// Use this when the resolving rule belongs to the binding itself (the binding
/// only ever matches one shape of input). When the rule is chosen where the
/// binding is registered (different rules in different binders, several
/// rules, or a new input type via `.transform`), implement [YxBinding]
/// directly and compose the entry via `.resolving(...)` /
/// `.resolvingAny(...)` instead.
///
/// ```dart
/// class OrderScopeBinding extends YxResolvingBinding<Order, OrderScope> {
///   @override
///   OrderScope provideOutput(Order input) => OrderScope(orderId: input.id);
///
///   @override
///   Future<void> initOutput({
///     required OrderScope output,
///     required Order input,
///   }) => output.init();
///
///   @override
///   Future<void> disposeOutput({
///     required OrderScope output,
///     required Order input,
///   }) => output.drop();
///
///   @override
///   YxOutputId? resolve(Order order) => order.id;
/// }
///
/// YxDefaultManualBinder<Order>(entries: [OrderScopeBinding()]);
/// ```
abstract class YxResolvingBinding<Input, Output extends Object>
    implements YxBinding<Input, Output>, YxBinderEntry<Input> {
  @override
  YxBinding<Input, Object> get binding => this as YxBinding<Input, Object>;

  @override
  Type get outputType => Output;

  @override
  YxBindingResolver<Input> get resolver => resolve;

  /// Resolves [Input] to an output id.
  YxOutputId? resolve(Input input);
}
