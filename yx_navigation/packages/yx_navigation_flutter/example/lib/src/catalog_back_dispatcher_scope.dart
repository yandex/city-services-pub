import 'package:flutter/widgets.dart';
import 'package:yx_navigation_flutter/yx_navigation_flutter.dart';

/// Lets an embedded example handle system back before the catalog.
class CatalogBackDispatcherScope extends InheritedWidget {
  const CatalogBackDispatcherScope({
    required this.dispatcher,
    required super.child,
    super.key,
  });

  final ChildBackButtonDispatcher dispatcher;

  static YxRouterConfig configure(BuildContext context, YxRouterConfig config) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<CatalogBackDispatcherScope>();
    if (scope == null) return config;

    return YxRouterConfig(
      backButtonDispatcher: scope.dispatcher,
      routerDelegate: config.routerDelegate,
      routeInformationParser: config.routeInformationParser,
      routeInformationProvider: config.routeInformationProvider,
    );
  }

  @override
  bool updateShouldNotify(CatalogBackDispatcherScope oldWidget) =>
      dispatcher != oldWidget.dispatcher;
}
