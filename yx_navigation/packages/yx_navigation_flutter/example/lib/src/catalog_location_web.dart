import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:web/web.dart' as web;

void configureHistory({
  required bool showingExample,
  required bool hasPathDeepLinks,
}) {
  setUrlStrategy(
    showingExample
        ? _ExampleUrlStrategy(hasPathDeepLinks: hasPathDeepLinks)
        : null,
  );
}

void openExample(String? name) {
  final query = Map.of(Uri.base.queryParameters)..remove('example');
  if (name != null) {
    query['example'] = name;
  }
  final url = Uri(
    path: Uri.base.path,
    queryParameters: query.isEmpty ? null : query,
  );
  web.window.location.assign(url.toString());
}

class _ExampleUrlStrategy extends HashUrlStrategy {
  const _ExampleUrlStrategy({required this.hasPathDeepLinks});

  final bool hasPathDeepLinks;
  static final _routeTree = RegExp(r'^/root(?:/|\$\?|$)');

  @override
  String getPath() {
    final path = super.getPath();
    if (path == '/' || path.startsWith('/#')) return path;
    if (hasPathDeepLinks && !_routeTree.hasMatch(path)) return path;
    return '/#$path';
  }

  @override
  String prepareExternalUrl(String internalUrl) {
    final uri = Uri.parse(internalUrl);
    return super.prepareExternalUrl(
      uri.hasFragment ? uri.fragment : internalUrl,
    );
  }

  @override
  void pushState(Object? state, String title, String url) {
    final current = Uri.parse(getPath());
    if (!current.hasFragment && Uri.parse(url).hasFragment) {
      replaceState(state, title, url);
    } else {
      super.pushState(state, title, url);
    }
  }
}
