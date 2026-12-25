import 'package:collection/collection.dart';
import 'package:yx_binder/src/base/yx_binder_entry.dart';
import 'package:yx_binder/src/base/yx_binding_output_readable.dart';
import 'package:yx_binder/src/binding/yx_binding_input.dart';

/// Common contract for any binder: exposes outputs according to the inputs.
abstract interface class YxBinder<Input> {
  /// Read-only access to the binding outputs.
  YxBindingOutputReadable<Input> get outputs;

  /// How this binder tells inputs apart: inputs equal by it are one input
  /// for every operation and must resolve to the same id (see
  /// [YxBindingResolver]). Consumers use it to detect an input change the
  /// way the binder does.
  Equality<YxBindingInput<Input>> get inputEquality;
}
