import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:yx_binder/yx_binder.dart';
import 'package:yx_binder_flutter/src/yx_binder_provider.dart';

/// Builder callback that receives the resolved [output] for a binding.
typedef YxBinderBuilderCallback<Output> = Widget Function(
  BuildContext context,
  Output output,
);

/// Widget that subscribes to a [YxBinder] for a specific [Output] type and
/// rebuilds when the output changes.
///
/// On mount, it calls [YxBindingOutputReadable.readOutput] and subscribes
/// to the output [YxBindingOutputReadable.readOutputStream].
///
/// The [binder] can be provided explicitly or obtained from the nearest
/// [YxBinderProvider].
class YxBinderBuilder<Input, Output extends Object> extends StatefulWidget {
  final YxBinderBuilderCallback<Output> builder;
  final WidgetBuilder? placeholder;
  final YxBindingInput<Input> input;
  final YxBinder<Input>? binder;

  const YxBinderBuilder({
    required this.builder,
    required this.input,
    super.key,
    this.binder,
    this.placeholder,
  });

  @override
  State<YxBinderBuilder<Input, Output>> createState() =>
      _YxBinderBuilderState<Input, Output>();
}

class _YxBinderBuilderState<Input, Output extends Object>
    extends State<YxBinderBuilder<Input, Output>> {
  late YxBinder<Input> _binder;
  Output? _output;
  StreamSubscription<Output?>? _subscription;

  @override
  void initState() {
    super.initState();
    _binder = widget.binder ??
        // ignore: avoid-inherited-widget-in-initstate
        YxBinderProvider.of<Input>(context, listen: false);

    _subscribeToOutputStream();
  }

  @override
  void didUpdateWidget(YxBinderBuilder<Input, Output> oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextBinder = widget.binder ?? YxBinderProvider.of<Input>(context);

    // Compare as the binder does: its inputEquality may tell apart values
    // that are `==`.
    final isSameBinding = nextBinder == _binder &&
        _binder.inputEquality.equals(oldWidget.input, widget.input);

    if (isSameBinding) {
      return;
    }

    _binder = nextBinder;
    _subscribeToOutputStream();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final binder = widget.binder ?? YxBinderProvider.of<Input>(context);

    if (_binder == binder) return;

    _binder = binder;
    _subscribeToOutputStream();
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
    _subscription?.cancel();
    _subscription = null;
    _output = null;

    super.dispose();
  }

  void _subscribeToOutputStream() {
    _subscription?.cancel();
    _output = _binder.outputs.readOutput<Output>(widget.input);
    _subscription = _binder.outputs
        .readOutputStream<Output>(widget.input)
        // Identity, not ==: a fresh output may be == to a disposed one.
        .where((output) => !identical(output, _output))
        .listen((output) {
      if (!mounted) {
        return;
      }

      setState(() => _output = output);
    });
  }
}
