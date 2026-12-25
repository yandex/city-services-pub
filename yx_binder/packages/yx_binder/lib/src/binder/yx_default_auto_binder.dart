import 'dart:async';
import 'dart:collection';

import 'package:collection/collection.dart';
import 'package:yx_binder/src/base/yx_auto_binder.dart';
import 'package:yx_binder/src/base/yx_binder_entry.dart';
import 'package:yx_binder/src/base/yx_binding.dart';
import 'package:yx_binder/src/base/yx_binding_output_readable.dart';
import 'package:yx_binder/src/binder/yx_binding_output_store.dart';
import 'package:yx_binder/src/binder/yx_binding_input_equality.dart';
import 'package:yx_binder/src/binder/yx_lifecycle.dart';
import 'package:yx_binder/src/binder/yx_resolver_result.dart';
import 'package:yx_binder/src/binding/yx_binding_input.dart';
import 'package:yx_binder/src/util/task_queue.dart';
import 'package:yx_binder/src/util/yx_binder_entry_extension.dart';
import 'yx_default_manual_binder.dart';

/// Consumer-driven binder that reference-counts binds per
/// ([YxBindingInput], output type) pair.
///
/// When the **first** consumer binds a given ([YxBindingInput], `Output`),
/// only that output type's entry is evaluated and the output is created
/// if the resolver matches.
///
/// Different inputs may resolve to the same output (equal [YxOutputId],
/// output type and scope). It lives until the **last** consumer of any of
/// those inputs unbinds. Unbinding one input and binding another that
/// resolves to the same output **before the queued release runs** (for
/// example, in the same frame) keeps the output.
///
/// Inputs with different [YxBindingInput.scope] values are tracked as
/// independent cells even when their [YxBindingInput.value] is equal,
/// allowing isolated scopes to coexist with shared ones on the same binder.
///
/// Creations and disposals run one at a time, in the order of the [bind] /
/// [unbind] calls; [dispose] disposes the remaining outputs in parallel.
/// Different binders do not wait for each other.
///
/// **Note:** the `prioritized()` resolver combinator must **not** be used with
/// this binder. Because each `bind` call evaluates only the single entry for
/// the requested output type, cross-entry priority checks will suppress a
/// match without creating the higher-priority output. Use
/// [YxDefaultManualBinder] for prioritized entries.
final class YxDefaultAutoBinder<Input> implements YxAutoBinder<Input> {
  @override
  final Equality<YxBindingInput<Input>> inputEquality;

  final YxBindingOutputStore<Input> _outputStore;
  final TaskQueue _taskQueue = TaskQueue();

  /// Consumers per input and output type.
  final HashMap<YxBindingInput<Input>, Map<Type, _Consumer>> _consumers;

  /// Number of (input, output type) consumers that resolved to each cell.
  ///
  /// Updated synchronously by [bind] / [unbind]; queued tasks consult it to
  /// decide whether a cell still has an owner.
  final _refCounts = <YxResolverResult, int>{};

  YxDefaultAutoBinder({
    required List<YxBinderEntry<Input>> entries,
    Equality<Input> inputEquality = const DefaultEquality(),
  }) : this._(
          entries: entries,
          inputEquality: YxBindingInputEquality<Input>(inputEquality),
        );

  YxDefaultAutoBinder._({
    required List<YxBinderEntry<Input>> entries,
    required this.inputEquality,
  })  : _outputStore = YxBindingOutputStore<Input>(
          entries: entries,
          inputEquality: inputEquality,
        ),
        _consumers = _createConsumersMap(inputEquality);

  @override
  YxBindingOutputReadable<Input> get outputs => _outputStore;

  @override
  YxOutputId? bind<Output extends Object>(YxBindingInput<Input> input) {
    final isDisposed = _disposing != null;

    if (isDisposed) {
      Zone.current.handleUncaughtError(
        StateError('bind<$Output> called after dispose'),
        StackTrace.current,
      );

      return null;
    }

    final entry = _outputStore.entryForOutputType<Output>();
    assert(entry != null, 'No YxBinderEntry registered for $Output');
    if (entry == null) {
      return null;
    }

    final consumers = _consumers[input] ??= {};
    final existing = consumers[Output];

    if (existing != null) {
      existing.count++;

      return existing.key?.id;
    }

    final key = _resolve(entry: entry, input: input);
    final consumer = consumers[Output] = _Consumer(key);

    if (key == null) {
      return null;
    }

    _refCounts.update(key, (count) => count + 1, ifAbsent: () => 1);
    _taskQueue.add(
      (_) => _createOutput(
        entry: entry,
        key: key,
        input: input,
        consumer: consumer,
      ),
    );

    return key.id;
  }

  @override
  void unbind<Output extends Object>(YxBindingInput<Input> input) {
    final consumers = _consumers[input];
    final consumer = consumers?[Output];

    if (consumers == null || consumer == null) {
      return;
    }

    if (consumer.count > 1) {
      consumer.count--;

      return;
    }

    consumers.remove(Output);

    if (consumers.isEmpty) {
      _consumers.remove(input);
    }

    final key = consumer.key;

    if (key == null) {
      return;
    }

    final refCount = (_refCounts[key] ?? 1) - 1;

    if (refCount > 0) {
      _refCounts[key] = refCount;

      return;
    }

    _refCounts.remove(key);
    _taskQueue.add((_) => _releaseOutput(key));
  }

  Future<AsyncError?>? _disposing;

  /// Completes when every operation requested before this call has finished,
  /// and [dispose] too if it has started by then. Errors keep their usual
  /// path and are not rethrown here.
  ///
  /// Do not await it inside `initOutput` / `disposeOutput` of this binder:
  /// the running callback is part of an operation it waits for, so it would
  /// never complete.
  Future<void> whenIdle() async {
    await _taskQueue.whenIdle();

    final disposing = _disposing;

    if (disposing != null) {
      await disposing;
    }
  }

  /// Disposes every output and stops the binder.
  ///
  /// Creations still queued are skipped. Repeated calls wait until the same
  /// disposal finishes. If it fails, every caller gets the original error and
  /// stack trace in its own error zone.
  ///
  /// Once it is called, [bind] reports a [StateError] to the current zone and
  /// returns `null`, and [unbind] does nothing.
  Future<void> dispose() async {
    final error = await (_disposing ??= _disposeOutputs().captureError());

    if (error != null) {
      Error.throwWithStackTrace(error.error, error.stackTrace);
    }
  }

  Future<void> _disposeOutputs() async {
    _consumers.clear();
    _refCounts.clear();

    try {
      await _taskQueue.dispose();
    } finally {
      await _outputStore.dispose();
    }
  }

  Future<void> _createOutput({
    required YxBinderEntry<Input> entry,
    required YxResolverResult key,
    required YxBindingInput<Input> input,
    required _Consumer consumer,
  }) async {
    // Create only for the binding that scheduled this task. If it is gone,
    // a task of a remaining owner creates the output with that owner's input.
    final isStillBound =
        identical(_consumers[input]?[entry.outputType], consumer);
    final isAlreadyCreated = _outputStore.outputs.containsKey(key);

    if (!isStillBound || isAlreadyCreated) {
      return;
    }

    final binding = entry.binding;
    final output = binding.provideOutput(input.value);
    final newOutputs = Map.of(_outputStore.outputs);
    newOutputs[key] = YxBindingOutputCell(
      output: output,
      binding: binding,
      input: input,
    );

    try {
      await guardAction(
        () => binding.initOutput(output: output, input: input.value),
      );
    } finally {
      _outputStore.update(newOutputs);
    }
  }

  /// Resolves [input] now, so the result stays fixed until unbind.
  ///
  /// A resolver failure does not throw from [bind]: it is reported to the
  /// current zone as an uncaught error, and the consumer is kept without a
  /// cell.
  YxResolverResult? _resolve({
    required YxBinderEntry<Input> entry,
    required YxBindingInput<Input> input,
  }) {
    try {
      return entry.resolveInput(input);
    } on Object catch (error, stackTrace) {
      Zone.current.handleUncaughtError(error, stackTrace);

      return null;
    }
  }

  Future<void> _releaseOutput(YxResolverResult key) async {
    // Re-acquired by another consumer after the release was scheduled.
    if (_refCounts.containsKey(key)) {
      return;
    }

    final cell = _outputStore.outputs[key];

    if (cell == null) {
      return;
    }

    // Removed before disposing: nobody may pick up an output being torn
    // down. The queue still waits for the dispose before the next task.
    _outputStore.update(Map.of(_outputStore.outputs)..remove(key));
    await cell.dispose();
  }

  static HashMap<YxBindingInput<Input>, Map<Type, _Consumer>>
      _createConsumersMap<Input>(
    Equality<YxBindingInput<Input>> inputEquality,
  ) =>
          HashMap<YxBindingInput<Input>, Map<Type, _Consumer>>(
            equals: inputEquality.equals,
            hashCode: inputEquality.hash,
            isValidKey: inputEquality.isValidKey,
          );
}

/// Reference count of one (input, output type) pair and the cell it
/// resolved to on its first [YxDefaultAutoBinder.bind].
final class _Consumer {
  final YxResolverResult? key;
  var count = 1;

  _Consumer(this.key);
}
