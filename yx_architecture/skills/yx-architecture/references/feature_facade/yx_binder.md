# Feature facade on yx_binder: the parameterized case

The parameterized facade keeps the contracts of [overview.md](overview.md) - `XxxInputDeps`, `XxxOutputDeps`, `XxxWidgetFactory`, `init()` and `dispose()` - and changes only what is inside the feature: instead of one `ScopeHolder`, the feature owns a long-lived feature scope, and that scope holds a `YxAutoBinder` which creates one screen scope per bound parameter. Read [overview.md](overview.md) first; this file covers only what differs.

The binder comes from [yx_binder](https://pub.dev/packages/yx_binder) (pure Dart) and [yx_binder_flutter](https://pub.dev/packages/yx_binder_flutter) (the widgets). Their API - bindings, resolvers, the queue, errors, the builder widgets - is covered by the skills that ship inside them, `yx-binder-fundamentals` and `yx-binder-flutter-fundamentals`. This file covers only how the binder fits into a feature.

Below, `Xxx` is the feature name in PascalCase and `XxxId` is the parameter a screen is opened with: an entity id or a small value object.

**When you need it:** a screen of the feature takes a parameter, such as an entity id, and needs dependencies built from it; the feature can be open several times at once with different parameters, or twice with the same one; a part of the feature has to live exactly as long as its widget is on screen. **When you do not:** the feature has one scope for its whole lifetime, or the parameter only changes how the screen looks - use the simple case from [overview.md](overview.md).

**Why a binder and not holders driven by the navigation state.** If a screen scope is created when a route node is pushed and dropped when it is popped, the drop happens as soon as the node leaves the stack, while the exit transition is still rendering the widget, and the widget reads a dropped scope. `YxAutoBinderBuilder` ties the scope to the widget instead: it binds on mount and unbinds on unmount, so the scope is dropped only after the transition has finished. This matters even when no two screens share a scope: the screen scopes use the long-lived state of the feature, and the binder drops them before that state is closed.

## What changes compared to the simple case

| | Simple case | Parameterized case |
|---|---|---|
| `XxxFeature` owns | `_scopeHolder`, a `ScopeHolder<XxxScopeContainer>` | `_featureScopeHolder`, a `BaseScopeHolder<XxxFeatureScope, XxxFeatureScopeContainer>` |
| Screen scope | the feature scope itself | one `XxxScopeHolder` per bound input, created and dropped by the binder |
| Long-lived state | in `XxxScope` | in `XxxFeatureScope`, handed to every screen scope through its holder |
| `widgetFactory` | a `late final` field built from `_scopeHolder` | a `dep` of `XxxFeatureScope`, read through `scope!` |
| `DefaultXxxWidgetFactory` depends on | `ScopeStateHolder<XxxScope>` | `YxAutoBinder<XxxId>` |
| `buildScreen(...)` | no arguments | takes `XxxId` |

The host keeps the same contract: it creates the feature, calls `init()` and `dispose()`, reads `XxxOutputDeps` and calls `widgetFactory.buildScreen(id)`. Whether the feature has one scope inside or many is the feature's business. The one new constraint is that `widgetFactory` exists only after `init()` (see "Wiring into the host").

## The Feature

```dart
class XxxFeature implements XxxOutputDeps {
  XxxFeature({required XxxInputDeps inputDeps})
      : _featureScopeHolder = XxxFeatureScopeHolder(inputDeps: inputDeps);
  final XxxFeatureScopeHolder _featureScopeHolder;

  Future<void> init() => _featureScopeHolder.create();
  Future<void> dispose() => _featureScopeHolder.drop();

  // OutputDeps. The `!` is acceptable: the host calls init() before reading any of them
  @override
  StateReadable<XxxDetails?> get selectedXxxState =>
      _featureScopeHolder.scope!.selectedXxxStateManager;

  @override
  XxxWidgetFactory get widgetFactory => _featureScopeHolder.scope!.widgetFactory;
}

abstract interface class XxxOutputDeps {
  StateReadable<XxxDetails?> get selectedXxxState;
  XxxWidgetFactory get widgetFactory;
}

abstract interface class XxxWidgetFactory {
  Widget buildScreen(XxxId id);
}
```

`XxxFeature` owns **only** `_featureScopeHolder`: no `_binder`, no map of holders, no `_widgetFactory` field. `dispose()` is a single `drop()`, because the binder and the long-lived state are deps of the feature scope and yx_scope disposes them.

`XxxOutputDeps` exposes feature-level things only. A screen scope lives and dies with a widget the host does not control, so nothing from it goes outward. When the host needs something a screen produces, the screen writes it into a feature-level state manager, here `SelectedXxxStateManager`.

## The long-lived feature scope

```dart
// read only by XxxFeature; the screens never see this interface
abstract interface class XxxFeatureScope {
  SelectedXxxStateManager get selectedXxxStateManager;
  XxxWidgetFactory get widgetFactory;
}

class XxxFeatureScopeHolder
    extends BaseScopeHolder<XxxFeatureScope, XxxFeatureScopeContainer> {
  XxxFeatureScopeHolder({required XxxInputDeps inputDeps}) : _inputDeps = inputDeps;
  final XxxInputDeps _inputDeps;

  @override
  XxxFeatureScopeContainer createContainer() =>
      XxxFeatureScopeContainer(inputDeps: _inputDeps);
}

class XxxFeatureScopeContainer extends ScopeContainer implements XxxFeatureScope {
  XxxFeatureScopeContainer({required XxxInputDeps inputDeps}) : _inputDeps = inputDeps;
  final XxxInputDeps _inputDeps;

  // long-lived state: survives opening and closing of individual screens
  late final _selectedXxxStateManagerDep = rawAsyncDep(
    () => SelectedXxxStateManager(),
    init: (_) async {},
    dispose: (stateManager) => stateManager.close(),
  );

  // the inferred type is YxDefaultAutoBinder<XxxId>, the class that declares dispose()
  late final _binderDep = rawAsyncDep(
    () => YxAutoBinder.create<XxxId>(
      entries: [
        YxBinding<XxxId, XxxScopeHolder>.anonymous(
          provideOutput: (_) => XxxScopeHolder(
            inputDeps: _inputDeps,
            selectedXxxStateManager: _selectedXxxStateManagerDep.get,
          ),
          initOutput: (holder, id) => holder.create(id),
          disposeOutput: (holder, _) => holder.drop(),
        ).resolving((id) => id),
      ],
    ),
    init: (_) async {},
    dispose: (binder) => binder.dispose(),
  );

  late final _widgetFactoryDep =
      dep(() => DefaultXxxWidgetFactory(binder: _binderDep.get));

  @override
  SelectedXxxStateManager get selectedXxxStateManager =>
      _selectedXxxStateManagerDep.get;

  @override
  XxxWidgetFactory get widgetFactory => _widgetFactoryDep.get;

  @override
  List<Set<AsyncDep>> get initializeQueue => [
        {_selectedXxxStateManagerDep},
        {_binderDep},
      ];
}
```

**The order of `initializeQueue` matters for disposal.** yx_scope disposes the queue in reverse, so the binder, listed after the state it hands out, goes first: its `dispose()` drops every screen scope that is still bound while `SelectedXxxStateManager` is still open, and only then the state manager is closed. If the two were in one set, they would be disposed concurrently, and a screen scope could still be using a closed state manager.

`XxxFeatureScope` holds `widgetFactory`, which looks like a breach of the rule "the scope interface holds only internal deps". The rule is about the interface the screens read, which here is the screen scope `XxxScope`. `XxxFeatureScope` is read only by `XxxFeature`.

Keep the binder dep with its inferred type or write it as `rawAsyncDep<YxDefaultAutoBinder<XxxId>>`: the interface `YxAutoBinder<XxxId>` has no `dispose()`. Write the type arguments of the binding out, `YxBinding<XxxId, XxxScopeHolder>`: the binder registers the entry under the type `XxxScopeHolder` and binds by exact type, so every builder has to ask for exactly that type.

## The screen scope

```dart
// what the screen widgets read
abstract interface class XxxScope {
  XxxDetailsStateManager get detailsStateManager;
  SelectedXxxStateManager get selectedXxxStateManager;
}

class XxxScopeContainer extends DataScopeContainer<XxxId> implements XxxScope {
  XxxScopeContainer({
    required super.data, // XxxId
    required XxxInputDeps inputDeps,
    required SelectedXxxStateManager selectedXxxStateManager,
  })  : _inputDeps = inputDeps,
        _selectedXxxStateManager = selectedXxxStateManager;
  final XxxInputDeps _inputDeps;
  final SelectedXxxStateManager _selectedXxxStateManager;

  late final _detailsStateManagerDep = rawAsyncDep(
    () => XxxDetailsStateManager(id: data, api: _inputDeps.api),
    init: (_) async {},
    dispose: (stateManager) => stateManager.close(),
  );

  @override
  XxxDetailsStateManager get detailsStateManager => _detailsStateManagerDep.get;

  @override
  SelectedXxxStateManager get selectedXxxStateManager => _selectedXxxStateManager;

  @override
  List<Set<AsyncDep>> get initializeQueue => [
        {_detailsStateManagerDep},
      ];
}

class XxxScopeHolder
    extends BaseDataScopeHolder<XxxScope, XxxScopeContainer, XxxId> {
  XxxScopeHolder({
    required XxxInputDeps inputDeps,
    required SelectedXxxStateManager selectedXxxStateManager,
  })  : _inputDeps = inputDeps,
        _selectedXxxStateManager = selectedXxxStateManager;
  final XxxInputDeps _inputDeps;
  final SelectedXxxStateManager _selectedXxxStateManager;

  @override
  XxxScopeContainer createContainer(XxxId data) => XxxScopeContainer(
        data: data,
        inputDeps: _inputDeps,
        selectedXxxStateManager: _selectedXxxStateManager,
      );
}
```

The binder calls `provideOutput` to get an empty holder, then `initOutput`, which is `create(id)`; the parameter reaches the container as `DataScopeContainer.data`. The screen scope gets the long-lived state and `XxxInputDeps` through the constructor of its holder.

Both holders of this case are `Base` holders with a scope interface, as `yx-scope-fundamentals` asks for production code; the plain `ScopeHolder<XxxScopeContainer>` is its exception for the simple facade only. Do not shorten the screen holder to `DataScopeHolder<XxxScopeContainer, XxxId>`.

yx_scope does not know about the screen scopes: they are outputs of the binder, not deps of a container. The lifetimes still nest, because the binder is disposed before the deps it hands out.

A screen with its own navigation keeps its `RouterSchema`, `RouteNodeStateManager`, `routerConfig` and navigator in the screen scope as well, so every open screen has its own stack. These entities are covered by the `yx-navigation-fundamentals` skill.

## The widget factory

```dart
// depends on the binder, not on a concrete holder
class DefaultXxxWidgetFactory implements XxxWidgetFactory {
  const DefaultXxxWidgetFactory({required YxAutoBinder<XxxId> binder})
      : _binder = binder;
  final YxAutoBinder<XxxId> _binder;

  @override
  Widget buildScreen(XxxId id) => YxAutoBinderBuilder<XxxId, XxxScopeHolder>.unique(
        binder: _binder,
        value: id,
        placeholder: (_) => XxxScreen.loading(),
        builder: (_, scopeHolder) => ScopeProvider<XxxScope>(
          holder: scopeHolder,
          child: ScopeBuilder<XxxScope>.withPlaceholder(
            placeholder: XxxScreen.loading(),
            builder: (_, scope) => XxxScreen(scope: scope),
          ),
        ),
      );
}
```

The builder gets the binder explicitly, so it needs no `YxAutoBinderProvider` above it.

The binder publishes the holder only after `create(id)` has finished, so the `placeholder` of the builder covers the loading of the screen scope. The `ScopeBuilder` placeholder appears only when the holder has no scope: its initialization failed, or it was dropped while the screen was still mounted.

### Who shares a screen scope

| Builder | Shared by | Use it for |
|---|---|---|
| `YxAutoBinderBuilder<XxxId, XxxScopeHolder>.unique(value: id, ...)` | nobody: each mounted builder gets its own scope | every screen with its own navigation (required, see below), and any screen state that has to stay separate for the same id |
| `YxAutoBinderBuilder<XxxId, XxxScopeHolder>(input: id.toInput(), ...)` | every builder with an equal id; the scope is dropped when the last of them unmounts | widgets without their own navigation that show one live state of the same entity; key the `ScopeProvider` by the holder (see below) |
| `YxAutoBinderBuilder<XxxId, XxxScopeHolder>(input: id.toScopedInput('name'), ...)` | builders with an equal id and the same name | groups that must stay apart for the same id, such as an editor and a preview; key the `ScopeProvider` by the holder (see below) |

A screen with its own navigation is bound only with `.unique`. Its scope holds one `YxRouterConfig`, whose router delegate owns one navigator key. With a shared input two screens of the same id would put two navigators with that key into the tree, and Flutter reports a duplicate `GlobalKey`.

With a shared input, do not rely on re-binding to reset a screen: the scope stays while another builder holds it, and an input bound again before the queued release runs, for example in the same frame, keeps the existing scope.

With a shared input, key the `ScopeProvider` by the holder. When the id of a mounted builder changes to one whose scope already exists, the builder switches to that scope in the same build, without the placeholder. The widgets below keep their `State`, so a ViewModel created in `initState` still reads the state managers of the old scope, and that scope is dropped when no other builder holds it. With the key the screen gets a new `State` together with the new scope:

```dart
builder: (_, scopeHolder) => ScopeProvider<XxxScope>(
  key: ObjectKey(scopeHolder),
  holder: scopeHolder,
  child: ...,
),
```

`.unique` does not need the key: the scope for the new id does not exist yet, so the screen goes through the placeholder.

A `.unique` scope does not survive a remount: when the subtree of the route is rebuilt with a new `State`, the old scope is dropped and a new one is created.

## Lifecycle

```
Host scope
  `-- XxxFeature                         lives while the host scope lives
        `-- XxxFeatureScopeHolder        create() in init(), drop() in dispose()
              +-- SelectedXxxStateManager      long-lived state of the feature
              +-- YxDefaultAutoBinder<XxxId>   manages the screen scopes
              |     +-- XxxScopeHolder (screen A, id 1)   alive while screen A is mounted
              |     `-- XxxScopeHolder (screen B, id 1)   alive while screen B is mounted
              `-- DefaultXxxWidgetFactory
```

1. **The feature starts.** The host calls `init()`. yx_scope creates the long-lived state, then the binder. No screen scope exists yet.
2. **A screen opens.** The host calls `widgetFactory.buildScreen(id)`. The builder mounts and binds, the binder creates the holder and calls `create(id)`, and the builder replaces its placeholder with the screen.
3. **The parameter changes on a mounted screen.** The builder unbinds the old input and binds the new one. With `.unique` the old scope is dropped and a new one is created; with a shared input the old scope lives on while another builder holds it. If the scope for the new parameter already exists, the builder switches to it without the placeholder, and the screen gets a new `State` only when the `ScopeProvider` is keyed by the holder (see "Who shares a screen scope").
4. **The screen closes.** The exit transition finishes, the builder unmounts and unbinds, and the binder calls `drop()` on the holder if this was its last consumer.
5. **The feature stops.** The host calls `dispose()`. The binder drops every screen scope that is still alive, then the long-lived state is closed.

**When a screen scope fails to initialize.** If `create(id)` throws, the binder still publishes the holder, the screen stays on the `ScopeBuilder` placeholder, and the exception surfaces as an uncaught asynchronous error: no widget receives it. When the screen closes, `drop()` on that holder hits a debug assertion of yx_scope. Expected failures, such as a failed request, belong in the state of a state manager inside the screen scope; let the async deps of the screen scope initialize without throwing.

**Do not wait for the network while a screen scope initializes.** The feature has one binder, and it creates and drops screen scopes one at a time. While `create(id)` of one screen waits for a server response, the screens opened after it stay on their placeholders, and `dispose()` of the feature does not complete. Start the loading in a state manager of the screen scope instead.

## Wiring into the host

The wiring is the same as in the simple case ([overview.md](overview.md), "Wiring into the host"), with four differences.

- **Read `widgetFactory` only after `init()`.** Here it is a getter over `scope!`, unlike the `late final` field of the simple case. The host `RouterSchema` reads it while it is being built, so in the `initializeQueue` of the host the async dep that builds the router config from that schema comes after the feature.
- **Pass the parameter through `arguments`.** The host navigator puts the id into the `arguments` of the route node, and the host `RouterSchema` reads it back and calls `widgetFactory.buildScreen(id)`. yx_navigation builds the page key from the route and its `arguments`, not from `extra`: two open screens with equal `arguments` get one page key, and `Navigator` fails an assertion in debug.
- **Tell apart two screens of the same id.** When the same id can be open twice, add one more value to `arguments` that differs for each opening, such as a counter kept by the host navigator.
- **Close by parameter.** When a screen asks the host to close it, the delegate method takes the parameter, so the host knows which of the open screens to pop. When the same id can be open twice, closing by id removes both screens: pass the value of the opening to `buildScreen` next to the id, and take it in the delegate method as well.

## The input value

- **Value equality.** The binder compares inputs with `==`, unless `inputEquality` is passed to `YxAutoBinder.create`. Use an immutable data class with `==` and `hashCode`, or an extension type that implements what it wraps: `extension type const XxxId(String value) implements String {}`. Without the `implements` clause the type does not satisfy the `Object` bound of `DataScopeContainer`, and the scope does not compile.
- **Stable across rebuilds.** An unequal input on rebuild moves the screen to another scope, and the screen loses its state. Bind only on what the dependencies of the screen scope are built from. Take presentation options, callbacks and widgets as separate parameters of `buildScreen` and pass them down the widget tree, for example through an `InheritedWidget` around `XxxScreen`.
- **Objects from the host for one screen.** When the host gives every screen its own objects, such as an API client, pass them to `buildScreen` next to the id and bind on a data class that holds the id and these objects. They usually have no value equality, so the host has to keep the same instances while the screen is open: objects created in the route builder are new on every rebuild.
- **One output type per entry.** A binder holds at most one entry per output type. Two kinds of screen scope need two holder types and two entries. Two entries of one type fail an assertion in debug, and in release the last one silently replaces the first.

## Checklist

Items 3 to 6 of the review checklist in [overview.md](overview.md) read differently here: the rule about internal deps applies to the screen scope `XxxScope`; `widgetFactory` is a `dep` of `XxxFeatureScope`; `DefaultXxxWidgetFactory` depends on `YxAutoBinder<XxxId>`; the feature holder is a `BaseScopeHolder<XxxFeatureScope, XxxFeatureScopeContainer>`. The other five apply as they are. On top of them:

- [ ] `XxxFeature` owns only `_featureScopeHolder` and has no `_binder`, holder map or `_widgetFactory` fields.
- [ ] The binder is a `rawAsyncDep` of `YxAutoBinder.create<XxxId>(...)` with `dispose: (binder) => binder.dispose()`, and it comes in `initializeQueue` after every async dep its `provideOutput` reads.
- [ ] Each entry spells out `YxBinding<XxxId, XxxScopeHolder>`, and every builder asks for the same output type.
- [ ] The screen holder is a `BaseDataScopeHolder<XxxScope, XxxScopeContainer, XxxId>`; `initOutput` calls `create(id)` and `disposeOutput` calls `drop()`.
- [ ] The sharing mode is chosen on purpose: `.unique` for every screen with its own navigation, `toInput()` only for widgets that share one scope per id.
- [ ] The input has value equality and stays equal across rebuilds.
- [ ] No screen scope is created or dropped outside the binder, by hand or from the navigation state.
- [ ] The host passes the id through `arguments`, and two openings of the same id differ in one more argument.
- [ ] `XxxOutputDeps` exposes only feature-level state, and the host reads `widgetFactory` only after `init()`.

## Typical mistakes

| # | Antipattern | Why |
|---|---|---|
| 1 | Screen holders created on push and dropped on pop by listening to the navigation state | The node leaves the stack before the exit transition ends, so the widget still reads a scope that is already dropped |
| 2 | `_binder`, a map of holders or `_widgetFactory` as fields of `XxxFeature` | The binder and the holders leave yx_scope: `dispose()` has to close them by hand and keep the order right. The factory needs the binder, which does not exist before `init()`. Keep all of them as deps of the feature scope |
| 3 | The binder listed before the long-lived state, or in the same set, in `initializeQueue` | The long-lived state is closed while screen scopes still use it, or concurrently with them |
| 4 | The binder declared with `dep`, or its dep typed as `YxAutoBinder<XxxId>` | With `dep` nobody disposes the binder, and screen scopes outlive the feature; with the interface type `dispose()` does not compile |
| 5 | A builder whose `Output` is an interface or a supertype of `XxxScopeHolder` | The binder binds by exact type. In debug `bind` fails an assertion, in release it does nothing and the builder shows its placeholder forever |
| 6 | Presentation options, callbacks or objects created during build inside the binder input | Fresh instances are unequal on every rebuild, so the scope is recreated and the screen loses its state |
| 7 | A shared input for screens with their own navigation | Two open screens of the same id get one scope and two navigators with one `GlobalKey` |
| 8 | An async dep of the screen scope that throws on an expected failure | The screen stays on its placeholder and the error reaches no widget. Keep load errors in the state of a state manager |
| 9 | `widgetFactory` or another `OutputDeps` getter read before `init()` completes | The getters go through `scope!`, which is null until then |
| 10 | An object of a screen scope exposed through `XxxOutputDeps` | The host gets an object whose lifetime belongs to a widget it does not own. Expose feature-level state and let the screen write into it |
