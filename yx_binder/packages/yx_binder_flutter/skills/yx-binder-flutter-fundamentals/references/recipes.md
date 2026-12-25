# yx_binder_flutter: recipes, yx_scope, antipatterns

Every recipe uses an `OrderControllerBinding` that extends `YxResolvingBinding<Order,
OrderController>` and resolves an order to `order.id`; how to write one is the
`yx-binder-fundamentals` skill. The widgets themselves are in [widgets.md](widgets.md).

## Recipe: an object per screen

Own the binder in a `State`, provide it above the routes, put the builder at the root of the screen:

```dart
class OrdersApp extends StatefulWidget {
  const OrdersApp({super.key});

  @override
  State<OrdersApp> createState() => _OrdersAppState();
}

class _OrdersAppState extends State<OrdersApp> {
  final _binder = YxAutoBinder.create<Order>(
    entries: [OrderControllerBinding(), OrderChatControllerBinding()],
  );

  @override
  void dispose() {
    _binder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        builder: (context, child) => YxAutoBinderProvider<Order>(
          binder: _binder,
          child: child ?? const SizedBox.shrink(),
        ),
        home: const OrderListScreen(),
      );
}

class OrderDetailsScreen extends StatelessWidget {
  const OrderDetailsScreen({required this.order, super.key});

  final Order order;

  @override
  Widget build(BuildContext context) => YxAutoBinderBuilder<Order, OrderController>(
        input: order.toInput(),
        placeholder: (_) => const Center(child: CircularProgressIndicator()),
        builder: (_, controller) => ValueListenableBuilder<String>(
          valueListenable: controller.status,
          builder: (_, status, __) => Text('Status: $status'),
        ),
      );
}
```

Push the screen and the controller is created; pop it and the controller is disposed. A second
screen of the same order with `order.toInput()` shares the controller, which lives until both are
popped. Entries of different output types (`OrderController`, `OrderChatController`) never clash,
even under the same id. Providing the binder in `MaterialApp.builder` makes it visible from every
route; a binder that only one feature needs is better provided above that feature.

## Recipe: a list that follows a set owned by other code

The owner pushes the set to a manual binder; each row reads its object and shows the placeholder
until it is ready and after it is removed.

```dart
class _OrderListState extends State<OrderList> {
  final _binder = YxManualBinder.create<Order>(entries: [OrderControllerBinding()]);
  final _orders = <Order>[const Order(id: '42'), const Order(id: '43')];

  @override
  void initState() {
    super.initState();
    _binder.replaceInputs(_orders.map((order) => order.toInput()));
  }

  @override
  void dispose() {
    _binder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => YxBinderProvider<Order>(
        binder: _binder,
        child: ListView(
          children: [
            for (final order in _orders)
              YxBinderBuilder<Order, OrderController>(
                input: order.toInput(),
                placeholder: (_) => const ListTile(title: Text('Loading...')),
                builder: (_, controller) => ListTile(title: Text(controller.orderId)),
              ),
          ],
        ),
      );
}
```

## Recipe: isolation

```dart
// Builders with the same key share; 'details' and 'preview' get separate controllers.
YxAutoBinderBuilder<Order, OrderController>(
  input: order.toScopedInput('details'),
  builder: (_, controller) => OrderDetails(controller: controller),
);

// One widget, one controller nobody else can join.
YxAutoBinderBuilder<Order, OrderController>.unique(
  value: order,
  builder: (_, controller) => OrderPreview(controller: controller),
);
```

## yx_binder_flutter or yx_scope_flutter

A yx_scope holder keeps one scope at a time: code calls `create()` and `drop()`, and
`ScopeProvider` only passes it down: `ScopeProvider.of<T>()` returns the current scope, and
`ScopeProvider.scopeHolderOf<T>()` the holder. A binder keeps many objects at once, one per output
id, creates and disposes them itself and counts who still needs each of them.

- One scope with its own start and end conditions, such as an account session - a yx_scope holder.
- One object per open screen or per item, or one object shared by several screens until the last of
  them closes - yx_binder_flutter.
- They combine: a binding's output can be a scope holder whose scope `initOutput` creates and
  `disposeOutput` drops (a recipe of the `yx-binder-fundamentals` skill). The UI still creates no
  scope: a `YxAutoBinderBuilder` only declares that its screen needs one, and the binding creates
  and drops the scope through the binder.

## Antipatterns

| # | Antipattern | Why |
|---|---|---|
| 1 | Creating the binder in `build` | every build gives a new binder, the builders rebind to it and recreate their objects, and nobody disposes the old binders |
| 2 | Expecting the provider to dispose the binder | providers only pass it down; the owner calls `dispose()` |
| 3 | `YxBinderBuilder` to keep an object alive | it never binds; with an auto binder nothing creates the output, with a manual one the input has to be in the set |
| 4 | `order.toScopedInput(Object())` in `build` | a new key on every build: the builder unbinds the old key and binds the new one, so the object is disposed and created again; use `.unique` |
| 5 | Waiting for a rebuild when the object's own state changes | the builder rebuilds only when the object instance changes; listen to the object inside `builder` |
| 6 | A provider and a builder with different `Input` type arguments, or `YxBinderBuilder` under `YxAutoBinderProvider` | the lookup is by exact type, so `of` throws a `StateError` |
| 7 | `prioritizedOver` in the entries of a binder used by `YxAutoBinderBuilder` | when the higher-priority rule matches, a builder of the fallback type gets no output and keeps the placeholder |
| 8 | Relying on the old object being disposed before the new one is created when a builder is replaced by one with a new key or switches binders | Flutter mounts the new builder first, so the new object is created first, even with one binder; different binders do not wait for each other at all. If the objects hold an exclusive resource (a camera, a single session): keep one builder and change its input - it unbinds the old input first, so within one binder the old object is disposed first; or resolve every user of the resource to one id so the object is shared. Never wait for the old object's release inside the new `initOutput`: the release is queued behind it, and both wait forever |
| 9 | Importing only `package:yx_binder_flutter` | bindings, `toInput()` and the binders live in `yx_binder`, which this package does not re-export |
| 10 | `YxAutoBinderBuilder` without type arguments and with an untyped `builder` parameter | `Output` is inferred as `Object`, which has no entry: `bind` fails an assert in debug and returns `null` in release, so the placeholder stays forever; always write both types, `YxAutoBinderBuilder<Order, OrderController>` |
