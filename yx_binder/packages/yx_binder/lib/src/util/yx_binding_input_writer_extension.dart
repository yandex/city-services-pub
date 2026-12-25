import 'package:yx_binder/src/base/yx_binding_input_writer.dart';
import 'package:yx_binder/src/binding/yx_binding_input.dart';

/// Extension methods for [YxBindingInputWriter].
extension YxBindingInputWriterExtension<Input> on YxBindingInputWriter<Input> {
  /// Removes all inputs from the writer.
  Future<void> removeAll() => replaceInputs(<YxBindingInput<Input>>[]);
}
