import 'package:flutter/widgets.dart';
import 'package:yx_binder/yx_binder.dart';
import 'package:yx_binder_flutter/src/yx_binder_builder.dart';

/// Provides a [YxBinder] to the widget subtree.
///
/// Descendant [YxBinderBuilder] widgets use this to locate the binder
/// they bind to. Place it above the subtree that needs access:
///
/// ```dart
/// YxBinderProvider(
///   binder: myBinder,
///   child: MyPage(),
/// )
/// ```
class YxBinderProvider<Input> extends InheritedWidget {
  final YxBinder<Input> binder;

  const YxBinderProvider({
    required this.binder,
    required super.child,
    super.key,
  });

  @override
  bool updateShouldNotify(YxBinderProvider<Input> oldWidget) =>
      binder != oldWidget.binder;

  /// Returns the nearest [YxBinder] of type [Input].
  ///
  /// Throws [StateError] if no provider is found.
  static YxBinder<Input> of<Input>(
    BuildContext context, {
    bool listen = true,
  }) {
    final binder = maybeOf<Input>(context, listen: listen);

    if (binder == null) {
      throw StateError(
        'YxBinderProvider<$Input> not found in context',
      );
    }
    return binder;
  }

  /// Returns the nearest [YxBinder] of type [Input],
  /// or `null` if none is found.
  static YxBinder<Input>? maybeOf<Input>(
    BuildContext context, {
    bool listen = true,
  }) {
    if (listen) {
      return context
          .dependOnInheritedWidgetOfExactType<YxBinderProvider<Input>>()
          ?.binder;
    }

    return context
        .getInheritedWidgetOfExactType<YxBinderProvider<Input>>()
        ?.binder;
  }
}
