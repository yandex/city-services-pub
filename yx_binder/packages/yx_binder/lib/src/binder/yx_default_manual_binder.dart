import 'dart:async';
import 'dart:collection';

import 'package:collection/collection.dart';
import 'package:yx_binder/src/base/yx_binding.dart';
import 'package:yx_binder/src/base/yx_binder_entry.dart';
import 'package:yx_binder/src/base/yx_binding_output_readable.dart';
import 'package:yx_binder/src/base/yx_manual_binder.dart';
import 'package:yx_binder/src/binder/yx_binding_output_store.dart';
import 'package:yx_binder/src/binder/yx_resolver_result.dart';
import 'package:yx_binder/src/binder/yx_binding_input_equality.dart';
import 'package:yx_binder/src/binder/yx_lifecycle.dart';
import 'package:yx_binder/src/binding/yx_binding_input.dart';
import 'package:yx_binder/src/util/task_queue.dart';
import 'package:yx_binder/src/util/yx_binder_entry_extension.dart';

/// Manual-driven binder that evaluates a fixed set of bindings against a
/// mutable set of inputs.
///
/// Bindings are declared upfront via `entries` and are immutable after
/// construction.
///
/// When an input is added, **every** entry is checked via
/// [YxBinderEntryExtension.resolveInput]. Several inputs may resolve to the
/// same output (equal [YxOutputId], output type and scope); such an output
/// lives until the last input that resolved to it is removed.
///
/// Inputs carry an optional scope via [YxBindingInput]. Inputs with
/// different scopes are treated as independent even when their values are
/// equal, producing separate output cells per scope.
///
/// Two strategies for managing inputs:
/// - **Incremental** — [addInput] / [removeInput] for one-at-a-time changes.
/// - **Reconciliation** — [replaceInputs] replaces the full set, automatically
///   disposing stale outputs and creating new ones.
///
/// All mutating operations are queued through an internal [TaskQueue],
/// so concurrent calls are safe and execute in FIFO order.
///
/// An operation waits for all of its lifecycle callbacks and fails with the
/// first error. Further errors of the same operation are reported to the
/// caller's zone as uncaught errors.
final class YxDefaultManualBinder<Input> implements YxManualBinder<Input> {
  @override
  final Equality<YxBindingInput<Input>> inputEquality;

  final YxBindingOutputStore<Input> _outputStore;

  YxDefaultManualBinder({
    required List<YxBinderEntry<Input>> entries,
    Equality<Input> inputEquality = const DefaultEquality(),
  }) : this._(
          entries: entries,
          inputEquality: YxBindingInputEquality<Input>(inputEquality),
        );

  YxDefaultManualBinder._({
    required List<YxBinderEntry<Input>> entries,
    required this.inputEquality,
  }) : _outputStore = YxBindingOutputStore<Input>(
          entries: entries,
          inputEquality: inputEquality,
        ) {
    _inputs = _createInputMap();
  }

  final _taskQueue = TaskQueue();

  /// Active inputs and the output cells each of them resolved to when it
  /// was added.
  late HashMap<YxBindingInput<Input>, List<YxResolverResult>> _inputs;

  /// Active inputs that resolved to each output cell.
  var _owners = <YxResolverResult, _Owners<Input>>{};

  @override
  YxBindingOutputReadable<Input> get outputs => _outputStore;

  @override
  Future<void> replaceInputs(Iterable<YxBindingInput<Input>> inputs) =>
      _taskQueue.add((zone) async {
        final newInputs = _createInputMap();
        final newOwners = <YxResolverResult, _Owners<Input>>{};

        for (final input in inputs) {
          final length = newInputs.length;
          final keys = newInputs.putIfAbsent(input, () => []);

          if (newInputs.length == length) {
            continue;
          }

          // A resolver failure throws here, before the binder state changes.
          _resolveInto(input: input, keys: keys, owners: newOwners);
        }

        _inputs = newInputs;
        _owners = newOwners;

        final newOutputs = Map.of(_outputStore.outputs);
        final removed = <YxBindingOutputCell<Input>>[];

        for (final key in newOutputs.keys.toList(growable: false)) {
          if (newOwners.containsKey(key)) {
            continue;
          }

          removed.add(newOutputs.remove(key)!);
        }

        final errors = <AsyncError>[];

        // Removed outputs disappear before their dispose starts.
        if (removed.isNotEmpty) {
          _outputStore.update(newOutputs);
          errors.addAll(
            await settleAll([for (final cell in removed) cell.dispose()]),
          );
        }

        final created = <YxResolverResult, YxBindingOutputCell<Input>>{};
        final initFutures = [
          for (final MapEntry(:key, value: owners) in newOwners.entries)
            if (!newOutputs.containsKey(key))
              _createOutput(
                key: key,
                binding: owners.binding,
                input: owners.creationInput,
                created: created,
              ),
        ];

        if (initFutures.isNotEmpty) {
          errors.addAll(await settleAll(initFutures));
        }

        if (created.isNotEmpty) {
          _outputStore.update({...newOutputs, ...created});
        }

        throwFirst(errors, zone: zone);
      });

  @override
  Future<void> addInput(YxBindingInput<Input> input) =>
      _taskQueue.add((zone) async {
        if (_inputs.containsKey(input)) {
          return;
        }

        final keys = <YxResolverResult>[];
        _resolveInto(input: input, keys: keys, owners: _owners);
        _inputs[input] = keys;

        final outputs = _outputStore.outputs;
        final created = <YxResolverResult, YxBindingOutputCell<Input>>{};
        final initFutures = [
          for (final key in keys)
            if (!outputs.containsKey(key))
              _createOutput(
                key: key,
                binding: _owners[key]!.binding,
                // Retry with the input of this operation, not a previous owner.
                input: input,
                created: created,
              ),
        ];

        if (initFutures.isEmpty) {
          return;
        }

        final errors = await settleAll(initFutures);

        if (created.isNotEmpty) {
          _outputStore.update({...outputs, ...created});
        }

        throwFirst(errors, zone: zone);
      });

  @override
  Future<void> removeInput(YxBindingInput<Input> input) =>
      _taskQueue.add((zone) async {
        final keys = _inputs.remove(input);

        if (keys == null) {
          return;
        }

        Map<YxResolverResult, YxBindingOutputCell<Input>>? newOutputs;
        final removed = <YxBindingOutputCell<Input>>[];

        for (final key in keys) {
          final owners = _owners[key];

          if (owners != null && owners.count > 1) {
            owners.count--;
            continue;
          }

          _owners.remove(key);

          if (!_outputStore.outputs.containsKey(key)) {
            continue;
          }

          newOutputs ??= Map.of(_outputStore.outputs);
          removed.add(newOutputs.remove(key)!);
        }

        if (newOutputs == null) {
          return;
        }

        // Removed outputs disappear before their dispose starts.
        _outputStore.update(newOutputs);
        throwFirst(
          await settleAll([for (final cell in removed) cell.dispose()]),
          zone: zone,
        );
      });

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

  /// Waits for queued operations, then disposes every output.
  ///
  /// Repeated calls wait until the same disposal finishes. If it fails, every
  /// caller gets the original error and stack trace in its own error zone.
  Future<void> dispose() async {
    final error = await (_disposing ??= _disposeOutputs().captureError());

    if (error != null) {
      Error.throwWithStackTrace(error.error, error.stackTrace);
    }
  }

  Future<void> _disposeOutputs() async {
    try {
      await _taskQueue.dispose();
      await _outputStore.dispose();
    } finally {
      _inputs.clear();
      _owners.clear();
    }
  }

  HashMap<YxBindingInput<Input>, List<YxResolverResult>> _createInputMap() =>
      HashMap<YxBindingInput<Input>, List<YxResolverResult>>(
        equals: inputEquality.equals,
        hashCode: inputEquality.hash,
        isValidKey: inputEquality.isValidKey,
      );

  /// Resolves [input] against every entry, appends the resolved cells to
  /// [keys] and counts [input] as an owner of each of them in [owners].
  ///
  /// Throws before touching [owners] if a resolver throws.
  void _resolveInto({
    required YxBindingInput<Input> input,
    required List<YxResolverResult> keys,
    required Map<YxResolverResult, _Owners<Input>> owners,
  }) {
    for (final entry in _outputStore.allEntries) {
      final key = entry.resolveInput(input);

      if (key != null) {
        keys.add(key);
      }
    }

    for (var i = 0; i < keys.length; i++) {
      final key = keys[i];
      final existing = owners[key];

      if (existing == null) {
        final binding = _outputStore.entryForType(key.outputType)!.binding;
        owners[key] = _Owners(binding: binding, creationInput: input);
      } else {
        existing.count++;
      }
    }
  }

  /// Provides the output for [key], adds its cell to [created] and returns
  /// its initialization.
  ///
  /// When [YxBinding.provideOutput] throws, nothing is added for that cell
  /// and the returned future fails with the error.
  Future<void> _createOutput({
    required YxResolverResult key,
    required YxBinding<Input, Object> binding,
    required YxBindingInput<Input> input,
    required Map<YxResolverResult, YxBindingOutputCell<Input>> created,
  }) =>
      guardAction(() {
        final value = input.value;
        final output = binding.provideOutput(value);
        created[key] = YxBindingOutputCell(
          output: output,
          binding: binding,
          input: input,
        );

        return binding.initOutput(output: output, input: value);
      });
}

/// Active inputs that resolved to one output cell.
final class _Owners<Input> {
  final YxBinding<Input, Object> binding;

  /// The input [YxDefaultManualBinder.replaceInputs] creates the cell for:
  /// the first one, in the given order, that resolved to it.
  final YxBindingInput<Input> creationInput;

  var count = 1;

  _Owners({required this.binding, required this.creationInput});
}
