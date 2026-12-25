# yx_binder cookbook

Short recipes for common tasks. Each output here is a plain class with `init()` and `dispose()`;
replace it with whatever object your app manages. Terms and full rules are in the
[Guide](guide.md). To tie an object to the widget tree in Flutter, see
[yx_binder_flutter](../packages/yx_binder_flutter/README.md).

The recipes create controllers with this binding. It tells the binder how to create, initialize
and dispose one `OrderController`, and `resolve` gives one controller per order id:

```dart
import 'package:yx_binder/yx_binder.dart';

class OrderControllerBinding extends YxResolvingBinding<Order, OrderController> {
  @override
  OrderController provideOutput(Order input) => OrderController(orderId: input.id);

  @override
  Future<void> initOutput({required OrderController output, required Order input}) =>
      output.init();

  @override
  Future<void> disposeOutput({required OrderController output, required Order input}) =>
      output.dispose();

  @override
  YxOutputId? resolve(Order order) => order.id;
}
```

`order.toInput()` comes from the package: it wraps any value into a `YxBindingInput`. The other
bindings below (`OfferBinding`, `AcceptedOrderBinding`, `ProfileBinding`) implement plain
`YxBinding`: the same three methods without `resolve`, and `.resolving(...)` gives the resolver
where they are registered. A binder keeps its objects until `dispose()`: call
`await binder.dispose()` when it is no longer needed.

- [An object per item of a changing collection](#an-object-per-item-of-a-changing-collection)
- [One object shared by several consumers](#one-object-shared-by-several-consumers)
- [Two kinds of object for one input](#two-kinds-of-object-for-one-input)
- [An object per navigation route](#an-object-per-navigation-route)
- [A separate object for the same value](#a-separate-object-for-the-same-value)
- [Waiting for the binder in tests](#waiting-for-the-binder-in-tests)

## An object per item of a changing collection

The app knows the whole set at once: orders, open documents, active downloads. Push the set to a
manual binder; it disposes objects of removed items and creates objects for new ones.

```dart
final binder = YxManualBinder.create<Order>(
  entries: [OrderControllerBinding()],
);

// On every change of the collection.
await binder.replaceInputs(orders.map((order) => order.toInput()));

// The controller of one order, or all of them.
final controller = binder.outputs.readOutput<OrderController>(order.toInput());
final controllers = binder.outputs.readAllOutputs<OrderController>();

// Or when you get single events instead of the whole set.
await binder.addInput(order.toInput());
await binder.removeInput(order.toInput());
```

`OrderControllerBinding` resolves an order to its id, so an updated order with the same id keeps
its controller. The controller is not created again and does not get the updated order: pass
status changes to it yourself.

`removeInput` finds the order by the binder's `inputEquality` (`==` by default) and the isolation
key; if nothing matches, it does nothing and the controller stays alive. The example's `Order`
compares all fields, so pass the order as the binder last got it, from `addInput` or the latest
`replaceInputs`, including its status. Send updated orders through `replaceInputs`: the binder then
holds the latest version. To remove by id alone, compare orders by id with `inputEquality`, for
example `EqualityBy` from `package:collection` (see the [Guide](guide.md#manual-driven-binder)).
Full example:
[`controller_per_order_example.dart`](../packages/yx_binder/example/lib/controller_per_order_example.dart).

## One object shared by several consumers

Several parts of the app need the controller of the same order, and none of them knows the whole
set of orders: for example, the order chat and the route tracker. Each consumer binds when it needs
the controller and unbinds when it is done. The controller lives until the last consumer leaves.

```dart
final binder = YxAutoBinder.create<Order>(
  entries: [OrderControllerBinding()],
);

// The chat opens. Keep the input: unbind needs an equal one.
final input = order.toInput();
final id = binder.bind<OrderController>(input); // the id of the order's controller
await binder.whenIdle();                        // the controller is created
final controller = binder.outputs.readOutputById<OrderController>(id!);

// The chat closes.
binder.unbind<OrderController>(input);
```

The tracker runs the same code: its `bind` gets the same id, so both share one controller, which
is disposed after the last of them unbinds. `bind` returns the id at once; the controller appears
when its `initOutput` completes, and `whenIdle()` waits for that. `unbind` looks the consumer up by
an input equal to the bound one: unbinding with an updated order that is no longer equal does
nothing, and the controller stays alive. Full example: [`shared_order_controller_example.dart`](../packages/yx_binder/example/lib/shared_order_controller_example.dart).

## Two kinds of object for one input

An order starts as an offer and becomes an accepted order. Each stage has its own controller, and
only one of them must exist at a time. Put the more specific entry first and make the other one its
fallback:

```dart
final binder = YxManualBinder.create<Order>(
  entries: AcceptedOrderBinding()
      // An id: this order needs the object; null: it does not.
      .resolving((order) => order.isAccepted ? order.id : null)
      .prioritizedOver(
        OfferBinding().resolving((order) => order.id),
      ),
);

// The same order before and after acceptance.
await binder.replaceInputs([offer.toInput()]);         // OfferController created
await binder.replaceInputs([acceptedOrder.toInput()]); // OfferController disposed,
                                                       // AcceptedOrderController created

final controller = binder.outputs.readOutputById<AcceptedOrderController>(acceptedOrder.id);
```

Priority picks one entry per input, so keep one version of each order in the set: with both
`offer` and `acceptedOrder` in it, both controllers exist. The resolver reads `isAccepted`, so the
equality of `Order` must include it: inputs equal by `inputEquality` must resolve the same way (the
example's `Order` compares all fields). Priority works only with the manual binder. Full example:
[`order_controllers_example.dart`](../packages/yx_binder/example/lib/order_controllers_example.dart).

## An object per navigation route

Routes in a navigation stack need their own objects: every open profile has a profile controller.
The stack is the source of truth, and it does not have to be tied to Flutter. A route node can be
as small as this:

```dart
class RouteNode {
  const RouteNode(this.route, this.arguments);

  final String route;                  // '/profile', '/settings'
  final Map<String, String> arguments; // {'profile_id': '7'}
}
```

Feed the stack to a manual binder: `.transform` turns a route node into the binding's own input,
`ProfileId`, and the resolver picks the routes that need an object.

```dart
final binder = YxManualBinder.create<RouteNode>(
  entries: [
    ProfileBinding()                         // YxBinding<ProfileId, ProfileController>
        .transform<RouteNode>(
          (node) => ProfileId(node.arguments['profile_id']!),
        )
        .resolving(
          (node) => node.route == '/profile'
              ? node.arguments['profile_id']
              : null,
        ),
  ],
);

// On every change of the navigation stack, a List<RouteNode>.
await binder.replaceInputs(stack.map((node) => node.toInput()));

final controller = binder.outputs.readOutputById<ProfileController>('7'); // profile 7
```

Two different profiles get two controllers, the same profile opened twice shares one, and a route
that is not a profile gets none. Full example (on yx_navigation):
[`navigation_example.dart`](../packages/yx_binder/example/lib/navigation_example.dart).

## A separate object for the same value

Two consumers use the same order but must not share its controller: the driver's flow and a support
tool that opens the same order. With the auto binder from the recipe above, give the second one
its own isolation key, the `scope` of its input:

```dart
binder.bind<OrderController>(order.toInput());                 // shared controller
binder.bind<OrderController>(order.toScopedInput('support'));  // its own controller
await binder.whenIdle();

final shared = binder.outputs.readOutputById<OrderController>(order.id);
final support =
    binder.outputs.readOutputById<OrderController>(order.id, scope: 'support');

// The support tool closes: unbind with the same key.
binder.unbind<OrderController>(order.toScopedInput('support'));
```

Consumers that pass the same order with the same key share one controller. A fresh `Object()` as the
key gives an object nobody else can join while you keep the key to yourself; keep it to unbind
later. See [Isolation keys](guide.md#isolation-keys-scope). Full example:
[`isolation_keys_example.dart`](../packages/yx_binder/example/lib/isolation_keys_example.dart).

## Waiting for the binder in tests

Creation and disposal are queued. In tests, wait for the queue with `whenIdle()` instead of
`Future.delayed(Duration.zero)`. `whenIdle()` belongs to `YxDefaultAutoBinder` and
`YxDefaultManualBinder`, which the `create` factories return; a variable typed as the `YxAutoBinder`
interface does not have it:

```dart
final binder = YxAutoBinder.create<Order>(entries: [OrderControllerBinding()]);

binder.bind<OrderController>(order.toInput());
await binder.whenIdle();
expect(binder.outputs.readOutput<OrderController>(order.toInput()), isNotNull);
```

Full example: [`order_controller_test.dart`](../packages/yx_binder/example/test/order_controller_test.dart).
