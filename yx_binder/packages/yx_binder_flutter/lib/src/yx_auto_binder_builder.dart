import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:yx_binder/yx_binder.dart';

import 'yx_auto_binder_provider.dart';

/// Builder callback that receives the acquired [output] for a binding.
typedef YxAutoBinderBuilderCallback<Output> = Widget Function(
  BuildContext context,
  Output output,
);

/// Widget that binds to a [YxAutoBinder] for a specific [Output] type and
/// rebuilds when the output changes.
///
/// Two modes are supported:
///
/// - The default constructor ([YxAutoBinderBuilder.new]) takes an explicit
///   [YxBindingInput]. Callers decide whether the input is shared
///   ([YxBindingInput.new]) or scoped by an explicit scope
///   ([YxBindingInput.scoped]).
///
/// - [YxAutoBinderBuilder.unique] takes the raw [Input] value and owns a
///   private scope object for the lifetime of its [State].
///   The output is isolated to this builder and torn down when the
///   widget is disposed.
///
/// On mount it calls [YxAutoBinder.bind]; on unmount (or when the input
/// changes) it calls [YxAutoBinder.unbind]. When the new input resolves to
/// the same output as the old one, the output is kept and not re-created.
///
/// The [binder] can be provided explicitly or obtained from the nearest
/// [YxAutoBinderProvider].
///
/// The old output may still be alive when the new one is created if:
/// - the [binder] changes: different binders do not wait for each other;
/// - the builder is replaced by a new one (for example, with another key):
///   Flutter mounts the new builder before it disposes the old one.
///
/// While no output is available, [placeholder] is shown (defaults to
/// [SizedBox.shrink]). If the [binder] is disposed under a mounted builder,
/// the builder keeps its last output.
class YxAutoBinderBuilder<Input, Output extends Object> extends StatefulWidget {
  final YxAutoBinderBuilderCallback<Output> builder;
  final WidgetBuilder? placeholder;
  final YxAutoBinder<Input>? binder;
  final _InputSource<Input> _source;

  /// Creates a builder that binds to [input].
  ///
  /// Use [YxBindingInput.new] for shared outputs and
  /// [YxBindingInput.scoped] when an explicit scope should control the
  /// sharing boundary.
  YxAutoBinderBuilder({
    required this.builder,
    required YxBindingInput<Input> input,
    super.key,
    this.binder,
    this.placeholder,
  }) : _source = _ExplicitInput<Input>(input);

  /// Creates a builder that owns a private scope object for the entire
  /// lifetime of its [State].
  ///
  /// The output is isolated to this widget: two such builders pointing at
  /// the same [value] each receive their own output instance, disposed
  /// when the widget is disposed.
  YxAutoBinderBuilder.unique({
    required this.builder,
    required Input value,
    super.key,
    this.binder,
    this.placeholder,
  }) : _source = _UniqueValue<Input>(value);

  @override
  State<YxAutoBinderBuilder<Input, Output>> createState() =>
      _YxAutoBinderBuilderState<Input, Output>();
}

class _YxAutoBinderBuilderState<Input, Output extends Object>
    extends State<YxAutoBinderBuilder<Input, Output>> {
  late YxAutoBinder<Input> _binder;
  late YxBindingInput<Input> _input;
  Output? _output;
  StreamSubscription<Output?>? _subscription;

  late final _uniqueScope = _UniqueScope();

  @override
  void initState() {
    super.initState();
    _input = _createInput(widget._source);
    _binder = widget.binder ??
        // ignore: avoid-inherited-widget-in-initstate
        YxAutoBinderProvider.of<Input>(context, listen: false);

    _bindAndSubscribe();
  }

  @override
  void didUpdateWidget(YxAutoBinderBuilder<Input, Output> oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextBinder = widget.binder ?? YxAutoBinderProvider.of<Input>(context);
    final nextInput = _createInput(widget._source);

    // Compare as the binder does: its inputEquality may tell apart values
    // that are `==`.
    final isSameBinding = nextBinder == _binder &&
        _binder.inputEquality.equals(nextInput, _input);

    if (isSameBinding) {
      return;
    }

    _binder.unbind<Output>(_input);
    _binder = nextBinder;
    _input = nextInput;
    _bindAndSubscribe();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final binder = widget.binder ?? YxAutoBinderProvider.of<Input>(context);

    if (_binder == binder) return;

    _binder.unbind<Output>(_input);
    _binder = binder;
    _bindAndSubscribe();
  }

  @override
  Widget build(BuildContext context) {
    final output = _output;

    if (output == null) {
      return widget.placeholder?.call(context) ?? const SizedBox.shrink();
    }

    return widget.builder(context, output);
  }

  @override
  void dispose() {
    _binder.unbind<Output>(_input);
    _subscription?.cancel();
    _subscription = null;
    _output = null;
    super.dispose();
  }

  YxBindingInput<Input> _createInput(_InputSource<Input> source) =>
      switch (source) {
        _ExplicitInput(:final input) => input,
        _UniqueValue(:final value) => YxBindingInput<Input>.scoped(
            value,
            scope: _uniqueScope,
          ),
      };

  void _bindAndSubscribe() {
    _subscription?.cancel();
    _subscription = null;
    final id = _binder.bind<Output>(_input);

    if (id == null) {
      _output = null;

      return;
    }

    // Read by the id from bind: the resolver is not re-run on every output
    // change.
    final outputs = _binder.outputs;
    final scope = _input.scope;
    _output = outputs.readOutputById<Output>(id, scope: scope);
    _subscription = outputs
        .readOutputStreamById<Output>(id, scope: scope)
        // Identity, not ==: a fresh output may be == to a disposed one.
        // `null` is skipped: once created, the output of a bound builder is
        // removed only when the binder itself is disposed, and the builder
        // then keeps showing it.
        .where((output) => output != null && !identical(output, _output))
        .listen((output) {
      if (!mounted) {
        return;
      }

      setState(() => _output = output);
    });
  }
}

/// Scope of one `.unique` builder. Compared by identity, so no other [State]
/// can produce an equal scope.
final class _UniqueScope {
  @override
  String toString() => describeIdentity(this);
}

sealed class _InputSource<Input> {
  const _InputSource();
}

final class _ExplicitInput<Input> extends _InputSource<Input> {
  final YxBindingInput<Input> input;

  const _ExplicitInput(this.input);
}

final class _UniqueValue<Input> extends _InputSource<Input> {
  final Input value;

  const _UniqueValue(this.value);
}
