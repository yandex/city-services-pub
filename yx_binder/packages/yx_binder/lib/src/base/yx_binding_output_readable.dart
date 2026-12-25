import 'dart:async';

import 'package:yx_binder/src/base/yx_binding.dart';
import 'package:yx_binder/src/base/yx_binder_entry.dart';
import 'package:yx_binder/src/binding/yx_binding_input.dart';

/// Read-only access to binding outputs.
abstract interface class YxBindingOutputReadable<Input> {
  /// Current [Output] for [input], or `null` if none.
  ///
  /// Re-runs the [YxBindingResolver] against `input.value` to determine
  /// the output id, then picks the output that matches the input's scope.
  ///
  /// [Output] is matched as in [readOutputById].
  Output? readOutput<Output extends Object>(YxBindingInput<Input> input);

  /// Current [Output] for the given [id], or `null` if none.
  ///
  /// Bypasses the [YxBindingResolver] — looks up directly by the output
  /// [id] that was produced when the input was first resolved. Returns
  /// the output bound under [scope] (or the shared output when [scope]
  /// is `null`).
  ///
  /// [Output] is either an entry's output type, which reads that entry's
  /// output, or any other type (usually a supertype of entry output types),
  /// which reads the output under [id] and [scope] that is an [Output]: at
  /// most one may match.
  Output? readOutputById<Output extends Object>(
    YxOutputId id, {
    Object? scope,
  });

  /// Stream of [Output] for [input] whenever it changes.
  ///
  /// Re-runs the resolver on every change of the binder's outputs. [Output]
  /// is matched as in [readOutput].
  Stream<Output?> readOutputStream<Output extends Object>(
    YxBindingInput<Input> input,
  );

  /// Stream of [Output] for the given [id] (and optional [scope])
  /// whenever it changes.
  ///
  /// Bypasses the [YxBindingResolver] — looks up directly by output [id].
  /// [Output] is matched as in [readOutputById].
  Stream<Output?> readOutputStreamById<Output extends Object>(
    YxOutputId id, {
    Object? scope,
  });

  /// All [Output] instances of that type, across every scope.
  Iterable<Output> readAllOutputs<Output extends Object>();

  /// Stream of all [Output]s of that type.
  ///
  /// Emits on every change of the binder's outputs, also when the outputs
  /// of this type stay the same.
  Stream<Iterable<Output>> readAllOutputStream<Output extends Object>();

  /// Map of [YxBindingInput] to [Output] for every output that is an
  /// [Output], including outputs of entries whose type is a subtype of it.
  ///
  /// An output shared by several inputs is listed under the input it was
  /// provided for, even after that input is gone. Keys are compared with the
  /// binder's input equality; distinct [YxBindingInput.scope] values are
  /// distinct keys.
  ///
  /// A key holds one output, so [Output] must match at most one entry type
  /// per input (for example, entries made exclusive with `prioritized()`);
  /// otherwise use [readAllOutputs].
  Map<YxBindingInput<Input>, Output> readRawOutputs<Output extends Object>();

  /// Stream of [readRawOutputs] snapshots.
  ///
  /// Emits a new snapshot on every change of the binder's outputs, also when
  /// the outputs of this type stay the same.
  Stream<Map<YxBindingInput<Input>, Output>>
      readRawOutputStream<Output extends Object>();
}
