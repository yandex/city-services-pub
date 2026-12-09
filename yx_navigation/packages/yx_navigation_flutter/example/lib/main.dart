import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'src/catalog_back_dispatcher_scope.dart';
import 'src/catalog_location_stub.dart'
    if (dart.library.js_interop) 'src/catalog_location_web.dart' as location;
import 'src/examples.dart';

const _catalogTitle = 'Navigation examples';

void main() {
  if (kIsWeb) {
    final example = Example.byName(Uri.base.queryParameters['example']);
    location.configureHistory(
      showingExample: example != null,
      hasPathDeepLinks: example?.hasPathDeepLinks ?? false,
    );
    // Each demo owns its URL fragment and browser history.
    final screen = example == null
        ? _Catalog(onOpen: (item) => location.openExample(item.name))
        : _ExamplePage(example, onClose: () => location.openExample(null));
    runApp(
      MaterialApp(
        title: example?.title ?? _catalogTitle,
        debugShowCheckedModeBanner: false,
        builder: (_, __) => screen,
      ),
    );
    return;
  }

  final router = _CatalogRouterDelegate();
  runApp(
    MaterialApp.router(
      title: _catalogTitle,
      debugShowCheckedModeBanner: false,
      routerDelegate: router,
      backButtonDispatcher: router.backDispatcher,
    ),
  );
}

class _CatalogRouterDelegate extends RouterDelegate<Example>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<Example> {
  @override
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  final backDispatcher = RootBackButtonDispatcher();
  MaterialPage<void>? _page;

  void _open(Example example) {
    _page = MaterialPage<void>(
      key: ValueKey(example),
      child: CatalogBackDispatcherScope(
        dispatcher: backDispatcher.createChildBackButtonDispatcher()
          ..takePriority(),
        child: _ExamplePage(
          example,
          onClose: () => navigatorKey.currentState!.pop(),
        ),
      ),
    );
    notifyListeners();
  }

  @override
  Future<void> setNewRoutePath(Example configuration) {
    _open(configuration);
    return SynchronousFuture<void>(null);
  }

  @override
  Widget build(BuildContext context) => Navigator(
        key: navigatorKey,
        pages: [
          MaterialPage<void>(child: _Catalog(onOpen: _open)),
          if (_page case final page?) page,
        ],
        onDidRemovePage: (page) {
          if (page == _page) {
            _page = null;
            notifyListeners();
          }
        },
      );
}

class _Catalog extends StatelessWidget {
  const _Catalog({required this.onOpen});

  final ValueChanged<Example> onOpen;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text(_catalogTitle)),
        body: ListView(
          children: [
            for (final section in exampleSections.entries) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
                child: Text(
                  section.key,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              for (final example in section.value)
                ListTile(
                  title: Text(example.title),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => onOpen(example),
                ),
            ],
          ],
        ),
      );
}

class _ExamplePage extends StatelessWidget {
  _ExamplePage(this.example, {required this.onClose})
      : app = example.buildApp();

  final Example example;
  final VoidCallback onClose;
  final Widget app;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          leadingWidth: 140,
          leading: TextButton.icon(
            onPressed: onClose,
            icon: const Icon(Icons.arrow_back),
            label: const Text('All examples'),
          ),
          title: Text(example.title),
          centerTitle: false,
        ),
        body: app,
      );
}
