# yx_binder

*Inputs in, outputs out. That simple.*

**Objects for inputs: created when an input appears, shared by inputs with the same id, disposed
when no input needs them anymore.**

A pure Dart library for the lifecycle of a changing set of objects: controllers, sessions,
subscriptions, DI scopes. You describe how to create, initialize and dispose an object for one
input. The binder does the bookkeeping as inputs come and go. Part of the
[yx_architecture](https://github.com/yandex/city-services-pub/tree/main/yx_architecture) family.

---

## 🤔 The problem

Take an app where several orders are in progress at once: an incoming offer, an accepted order, one
more waiting in a queue. Each order needs its own object that holds its state, subscriptions and
timers. Here it is an `OrderController`, but it can be any object that has to be set up and released:

```dart
class OrderController {
  OrderController({required this.orderId});

  final String orderId;

  Future<void> init() async {/* subscribe, load data, start timers */}

  Future<void> dispose() async {/* cancel and release everything */}
}
```

The controller must exist exactly while its order does: created when the order arrives, disposed
when it is gone. The set of orders changes all the time: orders arrive, get updated and go away. A
hand-written manager usually looks like this:

```dart
class OrderControllers {
  final _controllers = <String, OrderController>{};

  Future<void> onOrdersChanged(Set<Order> orders) async {
    final ids = {for (final order in orders) order.id};

    for (final id in _controllers.keys.toSet().difference(ids)) {
      await _controllers.remove(id)!.dispose();
    }

    for (final order in orders) {
      if (_controllers.containsKey(order.id)) continue;

      final controller = OrderController(orderId: order.id);
      await controller.init();
      _controllers[order.id] = controller;
    }
  }
}
```

It works on the happy path and hides several problems:

- if a new set arrives while the previous one is still being applied, both calls see the same order
  without a controller and create two controllers for it; one of them is never disposed;
- if `init()` throws, that controller is never disposed, and the orders after it get no controller;
- a second controller type (for example, one for an incoming offer and one for an accepted order)
  doubles every loop and adds rules for which of them wins.

With yx_binder the same manager is a declaration:

```dart
import 'package:yx_binder/yx_binder.dart';

class OrderControllerBinding extends YxResolvingBinding<Order, OrderController> {
  @override
  OrderController provideOutput(Order order) => OrderController(orderId: order.id);

  @override
  Future<void> initOutput({required OrderController output, required Order input}) =>
      output.init();

  @override
  Future<void> disposeOutput({required OrderController output, required Order input}) =>
      output.dispose();

  // `resolve` tells the binder which controller an order belongs to. The id
  // identifies an order uniquely, so each order gets exactly one controller.
  // The Order object itself is a poor key: when the same order comes again
  // with new fields (status, price), it is a new object with the same id,
  // and the controller is kept instead of being recreated.
  @override
  YxOutputId? resolve(Order order) => order.id;
}

final binder = YxManualBinder.create<Order>(
  entries: [OrderControllerBinding()],
);

// The whole update: dispose controllers of removed orders, create them for new ones.
Future<void> onOrdersChanged(Set<Order> orders) =>
    binder.replaceInputs(orders.map((order) => order.toInput()));

// Read now or listen to changes.
final controller = binder.outputs.readOutputById<OrderController>('42');
final controllers = binder.outputs.readAllOutputStream<OrderController>();
```

What the binder takes over:

- **Queue.** Operations run one at a time, in call order, so overlapping calls are safe. A failed
  operation does not block the next one.
- **Errors.** A failed callback does not stop the rest of the operation: other outputs are still
  created and disposed. An output whose `initOutput` failed is still published and is disposed when
  no input needs it anymore. Resolver failures and where errors go are covered in
  [Errors](../../docs/guide.md#errors).
- **Parallel lifecycle.** Outputs of one operation are disposed in parallel, then created in
  parallel: `replaceInputs` waits until every removed output is disposed before it creates new ones.
- **Sharing.** Inputs that resolve to the same id share one output; it lives until the last of them
  is removed.
- **Reactive reads.** Every output can be read synchronously or as a stream.
- **Several output types.** One input can produce outputs of several types. With a manual binder,
  entries can be prioritized so that only the first match produces an output (see [Two kinds of
  object for one input](../../docs/cookbook.md#two-kinds-of-object-for-one-input)).

## ✅ When to use it

- You need lifecycle management for a set of objects, independent of the UI.
- A feature needs several instances of the same object at once, each with its own parameters:
  several orders, chats or documents.
- A set of objects follows a changing collection: orders, rooms, downloads.
- Several consumers share one object, and it must live until the last of them leaves.

## 🚫 When you don't need it

- There is a single object with a fixed lifetime: create it and dispose it where it is owned.
- Objects are cheap, synchronous and not shared: a plain `Map` is simpler.

## 🤝 When consumers decide

The manual binder above suits an actor that knows the whole set of orders. Sometimes nobody knows
the whole set: separate parts of the app need the controller of one order, for example a chat with
the client and a route tracker. Each of them takes the controller when it starts and releases it
when it is done. The same binding works with a consumer-driven binder:

```dart
final binder = YxAutoBinder.create<Order>(
  entries: [OrderControllerBinding()],
);

// The first consumer creates the controller (creation is queued).
// `bind` returns the output id the order resolved to (`null` if it resolved
// to none) before the controller is created. Unbind either way.
final id = binder.bind<OrderController>(order.toInput());

// The second consumer shares it.
binder.bind<OrderController>(order.toInput());

// The controller appears when its `initOutput` completes, also when it fails;
// until then `readOutputById` returns null. `whenIdle` waits for the queued
// creation.
await binder.whenIdle();
final controller = binder.outputs.readOutputById<OrderController>(id!);

binder.unbind<OrderController>(order.toInput()); // one consumer left: still alive
binder.unbind<OrderController>(order.toInput()); // the last one left: disposed

await binder.dispose();
```

One binding, two binders: push the whole set with `replaceInputs(...)` (manual-driven), or let
consumers call `bind` / `unbind` (consumer-driven).

> Inputs are always passed as a `YxBindingInput<Input>` wrapper that pairs the value with an
> optional isolation key. Use `value.toInput()` for the default shared behavior or
> `value.toScopedInput('name')` to get a separate output for the same value. See
> [Isolation keys](../../docs/guide.md#isolation-keys-scope).

## 📖 Learn more

- **[Guide](../../docs/guide.md)** - concepts and the full reference: both binders, lifecycle order and
  errors, resolvers, priority, reactive reads, isolation keys.
- **[Cookbook](../../docs/cookbook.md)** - short recipes: an object per item of a collection, a shared
  object, two kinds of object for one input, an object per navigation route, a separate object for
  the same value, tests.
- **Full examples** in [`example`](example), one per recipe of the cookbook, in the same order:
  [a controller per order of a changing set](example/lib/controller_per_order_example.dart) (manual-driven),
  [a shared order controller](example/lib/shared_order_controller_example.dart) (consumer-driven),
  [order controllers with priority](example/lib/order_controllers_example.dart) (manual-driven; priority),
  [navigation on the yx_architecture stack](example/lib/navigation_example.dart) (manual-driven; yx_navigation, yx_scope, yx_state; `.transform`),
  [a separate controller for the same order](example/lib/isolation_keys_example.dart) (consumer-driven; isolation keys),
  [a test that waits for the binder](example/test/order_controller_test.dart) (consumer-driven; `whenIdle`).
- **Flutter:** [yx_binder_flutter](../yx_binder_flutter/README.md) ties an output to the widget
  tree.

## Agent skill

This package ships an [Agent Skill](https://agentskills.io/specification) called
`yx-binder-fundamentals`: the rules an AI coding agent needs to write and review yx_binder code.
It lives in `skills/` inside the package, so any project that has `yx_binder` as a direct
dependency can install it:

```sh
fvm dart run skills@ get --agent <claude|codex|cursor|copilot|cline|opencode|antigravity|generic>
```

The command comes from the [Dart skills CLI](https://dart.dev/ai/package-skills)
([announcement](https://dart.dev/blog/skills-cli-1-0-bundle-and-distribute-ai-agent-skills-for-your-packages))
and needs version 1.0 or newer of that CLI. Only direct dependencies are scanned: a Flutter app
that uses [yx_binder_flutter](../yx_binder_flutter/README.md) lists `yx_binder` in its
`pubspec.yaml` as well, and then gets the skills of both packages.
