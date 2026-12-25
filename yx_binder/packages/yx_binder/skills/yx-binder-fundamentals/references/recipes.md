# yx_binder: recipes and antipatterns

Each output here is a plain class with `init()` and `dispose()`, and `OrderControllerBinding` is the
`YxResolvingBinding` from [overview.md](overview.md#writing-a-binding) that resolves an order to its
id.

## Recipe: an object per item of a changing collection

The app knows the whole set. Push it to a manual binder on every change:

```dart
final binder = YxManualBinder.create<Order>(entries: [OrderControllerBinding()]);

await binder.replaceInputs(orders.map((order) => order.toInput()));

// Single events instead of the whole set.
await binder.addInput(order.toInput());
await binder.removeInput(order.toInput()); // the order as the binder last got it
```

An updated order with the same id keeps its controller. `removeInput` needs an input equal to the
one the binder holds: the order from `addInput` or from the latest `replaceInputs`, so send updates
through `replaceInputs`. If items are removed by id while their fields
change, compare inputs by id - then the resolver must not depend on the other fields either.
`EqualityBy` comes from `package:collection`, which the app lists in `dependencies`:

```dart
import 'package:collection/collection.dart';

final binder = YxManualBinder.create<Order>(
  inputEquality: EqualityBy((Order order) => order.id),
  entries: [OrderControllerBinding()],
);
```

## Recipe: one object shared by several consumers

Nobody knows the whole set; each consumer takes the object when it starts and releases it when it
is done. The output lives until the last consumer unbinds.

```dart
final binder = YxAutoBinder.create<Order>(entries: [OrderControllerBinding()]);

final id = binder.bind<OrderController>(order.toInput());
// ... later, when this consumer is done:
binder.unbind<OrderController>(order.toInput());
```

`bind` returns the id at once, but the output appears only after its `initOutput`. Read
`readOutputById<OrderController>(id!)` first, then listen to `readOutputStreamById` for the moment
it appears: binding an output that already exists emits no event, so a consumer that only listens
misses it.

## Recipe: two kinds of object for one input

An offer and an accepted order need different controllers, and only one may exist at a time. Use a
manual binder with priority - see [overview.md](overview.md#priority-among-entries-manual-binder-only).
A common supertype of the two reads whichever exists - see
[reading.md](reading.md#which-outputs-a-type-reads).

## Recipe: an object per navigation route

Feed every node of the yx_navigation tree to a manual binder; `.transform` turns a route node into
the binding's own input, and the resolver picks the routes that need an object. Two different
profiles get two controllers; the same profile opened twice resolves to the same id and shares one
controller until both routes are closed. A route that is not a profile gets none.

```dart
class Routes {
  static const profile = YxRoute(id: 'profile');
}

final binder = YxManualBinder.create<RouteNode>(
  // RouteNode's own == also compares extra data and children.
  inputEquality: const RouteNodeEquality.routeAndArguments(),
  entries: [
    ProfileBinding()
        // "!" is safe: a node without profile_id resolves to null, so no lifecycle call or mapper sees it.
        .transform<RouteNode>((node) => ProfileId(node.arguments['profile_id']!))
        .resolving(
          (node) => node.route == Routes.profile ? node.arguments['profile_id'] : null,
        ),
  ],
);

// On every navigation state: the root node and all its descendants.
final nodes = <RouteNode>[];
root.traverse((node) {
  nodes.add(node);

  return false; // do not stop
});
await binder.replaceInputs(nodes.map((node) => node.toInput()));
```

`node.route` is a `YxRoute`; comparing it with a string is always false. The full version is
`example/lib/navigation_example.dart` of the `yx_binder` package.

## Recipe: a DI scope per input

An output can be a yx_scope holder: `initOutput` creates the scope, `disposeOutput` drops it.

```dart
class ProfileScopeBinding implements YxBinding<ProfileId, ProfileScopeHolder> {
  @override
  ProfileScopeHolder provideOutput(ProfileId input) => ProfileScopeHolder();

  @override
  Future<void> initOutput({
    required ProfileScopeHolder output,
    required ProfileId input,
  }) =>
      output.create(input);

  @override
  Future<void> disposeOutput({
    required ProfileScopeHolder output,
    required ProfileId input,
  }) =>
      output.drop();
}
```

Here `ProfileScopeHolder` extends `DataScopeHolder<ProfileScopeContainer, ProfileId>`.
`YxBinding` is an interface, so a plain binding `implements` it and gets its resolver when it is
registered. `ProfileId` is a value type with `==` and `hashCode`, so it can be its own id:

```dart
final binder = YxManualBinder.create<ProfileId>(
  entries: [ProfileScopeBinding().resolving((profileId) => profileId)],
);
```

To keep the resolver in the binding itself, extend `YxResolvingBinding` instead, as
`OrderControllerBinding` does in [overview.md](overview.md#writing-a-binding).

## Recipe: your own entry modifier

A resolver is a plain function. Every `YxBinderEntry` exposes its own as `resolver`, and
`withResolver` returns the same entry, with the same binding and output type, under a new
resolver. `prioritized()` is built exactly this way, so an app can write its own modifier in an
extension:

```dart
extension OnlyWhenEntry<Input> on YxBinderEntry<Input> {
  /// The same entry, but only for the inputs that pass [test].
  YxBinderEntry<Input> onlyWhen(bool Function(Input input) test) =>
      withResolver((input) => test(input) ? resolver(input) : null);
}

final binder = YxManualBinder.create<Order>(
  entries: [
    OrderControllerBinding().onlyWhen((order) => !order.isArchived),
  ],
);
```

The modified entry replaces the original one in `entries`, not joins it: a binder takes one entry
per output type. `test` becomes part of the resolver, so it follows the same rules: it reads only
the input, and inputs equal by `inputEquality` pass or fail it alike.

## Antipatterns

| # | Antipattern | Why |
|---|---|---|
| 1 | Choosing the resolver without thinking about what identifies the object: `resolve(order) => order` when an order is identified by one or a few of its fields, usually `id` | resolving to the whole object is right only when every field identifies it. Otherwise an update of any other field gives a new id: the output is disposed and created again. Resolve to the fields that identify the object, `order.id` |
| 2 | A resolver that is not a pure function: besides its input, it reads a flag, a clock or other mutable state | the binder resolves an input when it is added or first bound and keeps that id, while `readOutput` runs the resolver again. Once the state changes, they disagree: `readOutput` returns `null` for an output that is alive, and the outputs no longer follow the flag. To turn an output on and off, add or bind the input only while the flag is on |
| 3 | Removing with an input that is no longer equal to the one the binder holds: `addInput(Order(id: 1, status: 'new').toInput())`, later `removeInput(Order(id: 1, status: 'accepted').toInput())`; the same with `bind` and `unbind` | with `==` over all fields, the default `inputEquality`, the second order is a different input. It is not found, nothing is removed, and the output stays alive. Remove with the input the binder holds (the order from `addInput` or the latest `replaceInputs`), or compare inputs by id: `inputEquality: EqualityBy((Order order) => order.id)` |
| 4 | `order.toScopedInput(Object())` written separately in `bind` and `unbind` | every `Object()` is a new unique key. The one created in `unbind` is not the key from `bind`, so nothing is unbound and the output stays alive. Create the key once, keep it, and pass the same object to both calls |
| 5 | `prioritizedOver` or `prioritized()` with `YxAutoBinder` | `YxAutoBinder` creates an output only for the type a consumer asked for: `bind<Output>` evaluates the entry of that type alone. Priority suppresses the requested type, and nobody requested the winner, so it is not created either: the input gets no output |
| 6 | Expecting a stream to emit the current value right after `listen` | the streams do not replay the current value: an output that already exists produces no event, so a consumer that waits for the first event misses it. Read the current value synchronously, then listen |
| 7 | `Future.delayed(Duration.zero)` in tests, or awaiting `whenIdle()`, `dispose()`, `addInput`, `removeInput` or `replaceInputs` inside a callback of the same binder | the first does not wait for a slow `initOutput`; the others wait for the operation that runs the callback and never complete. `bind` and `unbind` do not wait and are safe there |
| 8 | `bind` or `unbind` without a type argument, `binder.bind(order.toInput())` | `Output` becomes `Object`, which has no entry: `bind` fails an assert in debug and returns `null` in release, and `unbind` does nothing, so an output bound with its type stays alive; always write the output type, `bind<OrderController>(...)` |
