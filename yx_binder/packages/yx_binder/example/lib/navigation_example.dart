import 'dart:collection';

import 'package:rxdart/transformers.dart';
import 'package:yx_binder/yx_binder.dart';
import 'package:yx_navigation/yx_navigation.dart';
import 'package:yx_scope/yx_scope.dart';
import 'package:yx_state/yx_state.dart';

/// Example: yx_binder in the yx_architecture stack (manual-driven).
///
/// The only example that uses other yx packages: the navigation stack comes
/// from yx_navigation, each route gets a yx_scope scope, and the state lives
/// in yx_state. yx_binder itself does not depend on any of them; the other
/// examples use plain controllers.
///
/// Demonstrates reactive dependency scope creation and retrieval
/// based on the navigation stack state in a unified way.
///
/// ---
///
/// Each route has a registered `YxBinderEntry` with a resolver:
/// - **ProfileBinding** — matches `route == profile`, extracts `profile_id` and creates `ProfileScopeHolder`
/// - **SettingsBinding** — matches `route == settings`, extracts `settings_type` and creates `SettingsScopeHolder`.
///
/// ---
///
/// The implementation listens to `RouteNodeStateManager` state and feeds
/// the current route nodes into `YxManualBinder.replaceInputs()`.
Future<void> main() async {
  final navigationController = RouteNodeStateManager(
    routeNode: RouteNode.fromRoute(route: YxRoute(id: 'root')).toMutable()
      ..setChildren([RouteNode.fromRoute(route: Routes.home)]),
  );

  // Create YxManualBinder and register bindings.
  final binder = YxManualBinder.create<RouteNode>(
    // Override node equality — only argument changes matter.
    inputEquality: const RouteNodeEquality.routeAndArguments(),
    entries: [
      // Register profile binding.
      ProfileBinding()
          // Transform the raw RouteNode into the binding's expected input type.
          .transform<RouteNode>(
            (node) => ProfileId(node.arguments['profile_id']!),
          )
          // Define the condition under which ProfileScopeHolder should exist
          // and return the profile id as YxOutputId for later retrieval.
          .resolving(
            (input) => input.route == Routes.profile
                ? input.arguments['profile_id']
                : null,
          ),
      // Registration is analogous to profile, but without transform —
      // uses the raw RouteNode for demonstration purposes.
      SettingsBinding(),
    ],
  );

  final navigationSub = navigationController.stream
      .startWith(navigationController.state)
      // Listen to navigation state and replace inputs accordingly.
      .listen(
        (state) => binder.replaceInputs(
          YxRouteNodeIterable(state).map((node) => node.toInput()),
        ),
      );

  final binderSub = binder.outputs.readAllOutputStream().listen((output) {
    print('output: $output');
  });
  const profileId = '123';
  const settingsType = SettingsType.profile;

  // Push the profile route — ProfileScopeHolder is created and initialized.
  navigationController.push(
    Routes.profile,
    arguments: {'profile_id': profileId},
  );

  // Push the settings route — SettingsScopeHolder is created and initialized.
  navigationController.push(
    Routes.settings,
    arguments: {'settings_type': settingsType.name},
  );

  // Pop the settings route — SettingsScopeHolder is disposed.
  navigationController.pop();

  // Pop the profile route — ProfileScopeHolder is disposed.
  navigationController.pop();

  // Wait for results to be printed.
  await Future.delayed(const Duration(seconds: 1));

  await navigationController.close();
  await navigationSub.cancel();
  await binderSub.cancel();
  await binder.dispose();
}

class Routes {
  static const home = YxRoute(id: 'home');
  static const profile = YxRoute(id: 'profile');
  static const settings = YxRoute(id: 'settings');
}

// ─────────────────────────────────────────────────────────────
// Profile
// ─────────────────────────────────────────────────────────────
extension type ProfileId(String value) implements String {}

abstract interface class ProfileScope {
  ProfileStateManager get stateManager;
}

class ProfileScopeContainer extends DataScopeContainer<ProfileId>
    implements ProfileScope {
  ProfileScopeContainer({required super.data});

  late final _stateManagerDep = rawAsyncDep(
    () => ProfileStateManager(data),
    init: (_) async {},
    dispose: (dep) => dep.close(),
  );

  @override
  ProfileStateManager get stateManager => _stateManagerDep.get;

  @override
  List<Set<AsyncDep>> get initializeQueue => [
        {_stateManagerDep},
      ];
}

class ProfileScopeHolder
    extends DataScopeHolder<ProfileScopeContainer, ProfileId> {
  @override
  ProfileScopeContainer createContainer(ProfileId data) =>
      ProfileScopeContainer(data: data);
}

class ProfileStateManager extends StateManager<ProfileId> {
  ProfileStateManager(super.state);
}

/// YxBinding for the profile feature.
///
/// Input — ProfileId, Output — ProfileScopeHolder.
class ProfileBinding implements YxBinding<ProfileId, ProfileScopeHolder> {
  @override
  ProfileScopeHolder provideOutput(ProfileId input) => ProfileScopeHolder();

  @override
  Future<void> disposeOutput({
    required ProfileScopeHolder output,
    required ProfileId input,
  }) =>
      output.drop();

  @override
  Future<void> initOutput({
    required ProfileScopeHolder output,
    required ProfileId input,
  }) {
    return output.create(input);
  }
}

// ─────────────────────────────────────────────────────────────
// Settings
// ─────────────────────────────────────────────────────────────

enum SettingsType { profile, notifications, language }

class SettingsStateManager extends StateManager<SettingsType> {
  SettingsStateManager(super.state);
}

abstract interface class SettingsScope {
  SettingsStateManager get stateManager;
}

class SettingsScopeContainer extends DataScopeContainer<SettingsType>
    implements SettingsScope {
  SettingsScopeContainer({required super.data});

  late final _stateManagerDep = rawAsyncDep(
    () => SettingsStateManager(data),
    init: (_) async {},
    dispose: (dep) => dep.close(),
  );

  @override
  SettingsStateManager get stateManager => _stateManagerDep.get;

  @override
  List<Set<AsyncDep>> get initializeQueue => [
        {_stateManagerDep},
      ];
}

class SettingsScopeHolder
    extends DataScopeHolder<SettingsScopeContainer, SettingsType> {
  @override
  SettingsScopeContainer createContainer(SettingsType data) =>
      SettingsScopeContainer(data: data);
}

/// YxBinding for the settings feature using YxResolvingBinding.
///
/// Input — RouteNode, Output — SettingsScopeHolder.
///
/// Logic is analogous to ProfileBinding with a different Input type.
class SettingsBinding
    extends YxResolvingBinding<RouteNode, SettingsScopeHolder> {
  @override
  SettingsScopeHolder provideOutput(RouteNode input) => SettingsScopeHolder();

  @override
  Future<void> disposeOutput({
    required SettingsScopeHolder output,
    required RouteNode input,
  }) =>
      output.drop();

  @override
  Future<void> initOutput({
    required SettingsScopeHolder output,
    required RouteNode input,
  }) {
    final type = input.arguments['settings_type']!;

    return output.create(SettingsType.values.byName(type));
  }

  @override
  YxOutputId? resolve(RouteNode input) {
    return input.route == Routes.settings
        ? input.arguments['settings_type']
        : null;
  }
}

/// Helper Iterable for feeding RouteNode into YxManualBinder.replaceInputs().
class YxRouteNodeIterable extends Iterable<RouteNode> {
  final RouteNode _root;
  final bool deep;

  const YxRouteNodeIterable(this._root, {this.deep = true});

  @override
  Iterator<RouteNode> get iterator => _RouteNodeIterator(_root, deep: deep);

  @override
  bool get isEmpty => false;

  @override
  bool get isNotEmpty => true;

  @override
  RouteNode get first => _root;
}

class _RouteNodeIterator implements Iterator<RouteNode> {
  final Queue<RouteNode> _queue;
  final bool _deep;
  bool _rootEmitted;
  RouteNode? _current;

  _RouteNodeIterator(RouteNode root, {required bool deep})
      : _queue = Queue()..add(root),
        _deep = deep,
        _rootEmitted = false;

  @override
  RouteNode get current => _current!;

  @override
  bool moveNext() {
    if (_queue.isEmpty) {
      _current = null;

      return false;
    }

    final current = _current = _queue.removeFirst();

    if (_deep || !_rootEmitted) {
      _queue.addAll(current.children);
    }
    _rootEmitted = true;

    return true;
  }
}
