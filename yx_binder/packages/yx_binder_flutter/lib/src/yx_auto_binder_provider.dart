import 'package:flutter/widgets.dart';
import 'package:yx_binder/yx_binder.dart';
import '../yx_binder_flutter.dart';

/// Provides a [YxAutoBinder] to the widget subtree.
///
/// Descendant [YxAutoBinderBuilder] widgets use this to locate the binder
/// they bind to. Place it above the subtree that needs access:
///
/// ```dart
/// YxAutoBinderProvider(
///   binder: myAutoBinder,
///   child: MyPage(),
/// )
/// ```
class YxAutoBinderProvider<Input> extends InheritedWidget {
  final YxAutoBinder<Input> binder;

  const YxAutoBinderProvider({
    required this.binder,
    required super.child,
    super.key,
  });

  @override
  bool updateShouldNotify(YxAutoBinderProvider<Input> oldWidget) =>
      binder != oldWidget.binder;

  /// Returns the nearest [YxAutoBinder] of type [Input].
  ///
  /// Throws [StateError] if no provider is found.
  static YxAutoBinder<Input> of<Input>(
    BuildContext context, {
    bool listen = true,
  }) {
    final binder = maybeOf<Input>(context, listen: listen);

    if (binder == null) {
      throw StateError(
        'YxAutoBinderProvider<$Input> not found in context',
      );
    }
    return binder;
  }

  /// Returns the nearest [YxAutoBinder] of type [Input],
  /// or `null` if none is found.
  static YxAutoBinder<Input>? maybeOf<Input>(
    BuildContext context, {
    bool listen = true,
  }) {
    if (listen) {
      return context
          .dependOnInheritedWidgetOfExactType<YxAutoBinderProvider<Input>>()
          ?.binder;
    }

    return context
        .getInheritedWidgetOfExactType<YxAutoBinderProvider<Input>>()
        ?.binder;
  }
}
