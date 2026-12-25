import 'package:meta/meta.dart';
import 'package:yx_binder/src/base/yx_binder_entry.dart';
import 'package:yx_binder/src/base/yx_binding.dart';

@internal
final class YxBinderEntryImpl<Input> implements YxBinderEntry<Input> {
  @override
  final YxBindingResolver<Input> resolver;

  @override
  final YxBinding<Input, Object> binding;

  @override
  final Type outputType;

  const YxBinderEntryImpl({
    required this.resolver,
    required this.binding,
    required this.outputType,
  });
}
