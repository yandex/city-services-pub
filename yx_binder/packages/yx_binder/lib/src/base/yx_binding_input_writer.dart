import 'package:yx_binder/src/binding/yx_binding_input.dart';

/// Write-side contract for managing the set of active inputs.
abstract interface class YxBindingInputWriter<Input> {
  /// Adds a single [input].
  Future<void> addInput(YxBindingInput<Input> input);

  /// Removes a single [input]. No-op if not present.
  Future<void> removeInput(YxBindingInput<Input> input);

  /// Replaces the entire input set.
  ///
  /// [inputs] is read when the queued operation starts, not when it is
  /// called.
  Future<void> replaceInputs(Iterable<YxBindingInput<Input>> inputs);
}
