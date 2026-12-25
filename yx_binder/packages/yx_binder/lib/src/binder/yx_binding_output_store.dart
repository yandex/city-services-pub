import 'dart:async';
import 'dart:collection';

import 'package:collection/collection.dart';
import 'package:meta/meta.dart';
import 'package:yx_binder/src/base/yx_binding.dart';
import 'package:yx_binder/src/base/yx_binder_entry.dart';
import 'package:yx_binder/src/base/yx_binding_output_readable.dart';
import 'package:yx_binder/src/binder/yx_lifecycle.dart';
import 'package:yx_binder/src/binder/yx_resolver_result.dart';
import 'package:yx_binder/src/binding/yx_binding_input.dart';
import 'package:yx_binder/src/util/yx_binder_entry_extension.dart';

@internal
final class YxBindingOutputStore<Input>
    implements YxBindingOutputReadable<Input> {
  YxBindingOutputStore({
    required List<YxBinderEntry<Input>> entries,
    required Equality<YxBindingInput<Input>> inputEquality,
  }) : _inputEquality = inputEquality {
    for (final entry in entries) {
      assert(
        !_entries.containsKey(entry.outputType),
        'Duplicate binding for ${entry.outputType}',
      );
      _entries[entry.outputType] = entry;
    }
  }

  final _entries = <Type, YxBinderEntry<Input>>{};

  /// The binder's input equality; keys of the raw output maps use it.
  final Equality<YxBindingInput<Input>> _inputEquality;
  final _outputStreamController = StreamController<
      Map<YxResolverResult, YxBindingOutputCell<Input>>>.broadcast();

  var _outputs = <YxResolverResult, YxBindingOutputCell<Input>>{};

  /// Current outputs keyed by the [YxResolverResult] address of each cell.
  ///
  /// **Mutate only via [update] method**.
  Map<YxResolverResult, YxBindingOutputCell<Input>> get outputs => _outputs;

  Iterable<YxBinderEntry<Input>> get allEntries => _entries.values;

  @override
  // Inlined for the same reason as [readOutputById].
  @pragma('vm:prefer-inline')
  Output? readOutput<Output extends Object>(YxBindingInput<Input> input) {
    final entry = _entries[Output];

    if (entry != null) {
      return _outputs[entry.resolveInput(input)]?.output as Output?;
    }

    return _findSupertypeOutputForInput<Output>(
      outputs: _outputs,
      input: input,
    );
  }

  /// A registered entry type addresses its own cell, so a consumer always
  /// reads the entry it bound. Any other type (usually a supertype of entry
  /// types) matches the cells of every entry under [id]: at most one may
  /// match.
  @override
  // Inlined: with [Output] known at the call site the compiler can fold the
  // key type and the cast.
  @pragma('vm:prefer-inline')
  Output? readOutputById<Output extends Object>(
    YxOutputId id, {
    Object? scope,
  }) {
    // The exact key goes first: this is the read path of bound builders.
    // Only the entry registered for [Output] creates a cell under it.
    final key = YxResolverResult(id: id, outputType: Output, scope: scope);
    final cell = _outputs[key];

    if (cell != null) {
      return cell.output as Output;
    }

    // An entry type without a cell has no output; it never reads the
    // output of another entry.
    if (_entries.containsKey(Output)) {
      return null;
    }

    return _findSupertypeOutputById<Output>(
      outputs: _outputs,
      id: id,
      scope: scope,
    );
  }

  @override
  Stream<Output?> readOutputStream<Output extends Object>(
    YxBindingInput<Input> input,
  ) {
    final stream = _outputStreamController.stream;
    final entry = _entries[Output];

    // The entry is looked up once; its resolver still runs on every event.
    if (entry != null) {
      return stream
          .map((map) => map[entry.resolveInput(input)]?.output as Output?)
          .distinct(_isSame);
    }

    return stream
        .map(
          (map) => _findSupertypeOutputForInput<Output>(
            outputs: map,
            input: input,
          ),
        )
        .distinct(_isSame);
  }

  @override
  Stream<Output?> readOutputStreamById<Output extends Object>(
    YxOutputId id, {
    Object? scope,
  }) {
    final stream = _outputStreamController.stream;

    // The exact key is built once: this is the read path of bound builders.
    if (_entries.containsKey(Output)) {
      final key = YxResolverResult(id: id, outputType: Output, scope: scope);

      return stream.map((map) => map[key]?.output as Output?).distinct(_isSame);
    }

    return stream
        .map(
          (map) => _findSupertypeOutputById<Output>(
            outputs: map,
            id: id,
            scope: scope,
          ),
        )
        .distinct(_isSame);
  }

  @override
  Iterable<Output> readAllOutputs<Output extends Object>() =>
      _outputs.values.map((entry) => entry.output).whereType<Output>();

  @override
  Stream<Iterable<Output>> readAllOutputStream<Output extends Object>() =>
      _outputStreamController.stream.map(
        (map) => map.values.map((entry) => entry.output).whereType<Output>(),
      );

  @override
  Stream<Map<YxBindingInput<Input>, Output>>
      readRawOutputStream<Output extends Object>() =>
          _outputStreamController.stream.map(_collectOutputsOfType<Output>);

  @override
  Map<YxBindingInput<Input>, Output> readRawOutputs<Output extends Object>() =>
      _collectOutputsOfType<Output>(_outputs);

  YxBinderEntry<Input>? entryForOutputType<Output extends Object>() =>
      _entries[Output];

  YxBinderEntry<Input>? entryForType(Type outputType) => _entries[outputType];

  void update(Map<YxResolverResult, YxBindingOutputCell<Input>> value) {
    final isClosed = _outputStreamController.isClosed;

    if (isClosed) {
      assert(false, 'Cannot update a closed output store');

      return;
    }

    _outputs = value;
    _outputStreamController.add(value);
  }

  Future<void> dispose() async {
    if (_outputStreamController.isClosed) {
      return;
    }

    final cells = _outputs.values.toList(growable: false);
    // Replace instead of clearing: emitted snapshots must stay immutable.
    // Entries are kept: paused listeners still resolve inputs against them
    // when they receive the pending events.
    _outputs = {};
    // Outputs disappear before their dispose starts, as in every removal.
    _outputStreamController.add(_outputs);
    // Not awaited: a paused listener would otherwise block disposal.
    _outputStreamController.close();

    throwFirst(
      await settleAll([for (final cell in cells) cell.dispose()]),
      zone: Zone.current,
    );
  }

  Map<YxBindingInput<Input>, Output>
      _collectOutputsOfType<Output extends Object>(
    Map<YxResolverResult, YxBindingOutputCell<Input>> map,
  ) {
    assert(
      _hasOneOutputTypePerInput<Output>(map),
      'Outputs of several entry types matching $Output exist for one input; '
      'the raw map keeps only one of them. Use readAllOutputs, or a type '
      'that matches a single entry type.',
    );

    final result = LinkedHashMap<YxBindingInput<Input>, Output>(
      equals: _inputEquality.equals,
      hashCode: _inputEquality.hash,
      isValidKey: _inputEquality.isValidKey,
    );

    for (final YxBindingOutputCell(:input, :output) in map.values) {
      if (output is Output) {
        result[input] = output;
      }
    }

    return result;
  }

  /// Whether no input has outputs of two different entry types that both
  /// match [Output] (a supertype, or an entry type another entry extends).
  bool _hasOneOutputTypePerInput<Output extends Object>(
    Map<YxResolverResult, YxBindingOutputCell<Input>> map,
  ) {
    final types = HashMap<YxBindingInput<Input>, Type>(
      equals: _inputEquality.equals,
      hashCode: _inputEquality.hash,
      isValidKey: _inputEquality.isValidKey,
    );

    for (final MapEntry(:key, value: cell) in map.entries) {
      if (cell.output is! Output) {
        continue;
      }

      final type = types.putIfAbsent(cell.input, () => key.outputType);

      if (type != key.outputType) {
        return false;
      }
    }

    return true;
  }

  Output? _findSupertypeOutputById<Output extends Object>({
    required Map<YxResolverResult, YxBindingOutputCell<Input>> outputs,
    required YxOutputId id,
    required Object? scope,
  }) =>
      _findSupertypeOutput<Output>(
        outputs: outputs,
        keyFor: (entry) => YxResolverResult(
          id: id,
          outputType: entry.outputType,
          scope: scope,
        ),
        target: id,
      );

  Output? _findSupertypeOutputForInput<Output extends Object>({
    required Map<YxResolverResult, YxBindingOutputCell<Input>> outputs,
    required YxBindingInput<Input> input,
  }) =>
      _findSupertypeOutput<Output>(
        outputs: outputs,
        keyFor: (entry) => entry.resolveInput(input),
        target: input,
      );

  /// The single output that is an [Output] among the cells [keyFor] gives
  /// for every entry; [target] (the id or input read) names it in the assert.
  Output? _findSupertypeOutput<Output extends Object>({
    required Map<YxResolverResult, YxBindingOutputCell<Input>> outputs,
    required YxResolverResult? Function(YxBinderEntry<Input> entry) keyFor,
    required Object target,
  }) {
    Output? found;

    for (final entry in _entries.values) {
      final output = outputs[keyFor(entry)]?.output;

      if (output is! Output) {
        continue;
      }

      assert(
        found == null,
        'Outputs of several entry types matching $Output exist for $target; '
        'read by an exact entry type.',
      );
      // Release builds keep the first match in registration order.
      found ??= output;
    }

    return found;
  }
}

/// [identical] as a plain function for `Stream.distinct`: the tear-off of
/// `identical` itself is called much slower on every event.
bool _isSame(Object? a, Object? b) => identical(a, b);

/// One materialized output in a [YxBindingOutputStore] state.
@internal
final class YxBindingOutputCell<Input> {
  final Object output;
  final YxBinding<Input, Object> binding;

  /// The [YxBindingInput] wrapper this output was provided for.
  ///
  /// Carries both the raw domain value (via [YxBindingInput.value]) and
  /// the scope (via [YxBindingInput.scope]).
  final YxBindingInput<Input> input;

  const YxBindingOutputCell({
    required this.output,
    required this.binding,
    required this.input,
  });
}
