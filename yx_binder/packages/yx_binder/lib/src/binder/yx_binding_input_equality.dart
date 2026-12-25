import 'package:collection/collection.dart';
import 'package:meta/meta.dart';
import 'package:yx_binder/src/binding/yx_binding_input.dart';

/// Adapts a user-supplied [Equality] over the raw `Input` value into an
/// [Equality] over the [YxBindingInput] wrapper.
///
/// Composes the user's value equality with scope equality (`==`), so
/// `inputEquality` stays defined in terms of the public `Input` type while
/// the binder tracks inputs and consumers by the wrapper.
@internal
final class YxBindingInputEquality<Input>
    implements Equality<YxBindingInput<Input>> {
  final Equality<Input> _valueEquality;

  const YxBindingInputEquality(this._valueEquality);

  @override
  bool equals(YxBindingInput<Input> a, YxBindingInput<Input> b) =>
      a.scope == b.scope && _valueEquality.equals(a.value, b.value);

  @override
  int hash(YxBindingInput<Input> wrapper) =>
      Object.hash(_valueEquality.hash(wrapper.value), wrapper.scope);

  @override
  bool isValidKey(Object? o) => o is YxBindingInput<Input>;
}
