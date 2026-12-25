# yx_binder: concepts and choosing a binder

The entry point: the concepts, when the package is worth it, the two binders, how to write bindings
and entries. The queue, errors and tests are in [lifecycle.md](lifecycle.md); reads are in
[reading.md](reading.md); recipes and antipatterns are in [recipes.md](recipes.md).

## Concepts

- **Input** - the value an output is created for: an order, a room id, a route node. It is always
  passed wrapped in `YxBindingInput<Input>`: `value.toInput()` for the shared case,
  `value.toScopedInput(key)` for an isolated one.
- **Output** - the object the binder owns for an input: a controller, a session, a DI scope holder.
- **Binding** - `YxBinding<Input, Output>`: `provideOutput(input)` creates the output
  synchronously, `initOutput(output:, input:)` and `disposeOutput(output:, input:)` are async.
- **Resolver** - `YxOutputId? Function(Input value)`. Inputs with the same id share one output;
  `null` means this input needs no output of this binding. `YxOutputId` is any `Object` with a
  stable `==` and `hashCode`.
- **Entry** - a binding plus its resolver: `binding.resolving(...)`, or a `YxResolvingBinding`
  used directly. A binder takes a list of entries, **one per output type**; a second entry for the
  same type fails an assert in debug. Ids of different output types never collide.
- **Isolation key** - the optional `scope` of a `YxBindingInput`. Equal values with different keys
  get separate outputs. Not related to yx_scope scopes.

## When the package is needed, and when it is not

Use it when a set of objects follows a changing collection (orders, chats, downloads), when a
feature needs several instances of the same object at once, or when several consumers share one
object that must live until the last of them leaves.

Skip it when there is a single object with a fixed lifetime (create and dispose it where it is
owned), or when the objects are cheap, synchronous and not shared - a plain `Map` is simpler.

## Choosing a binder

| What decides which inputs exist | Binder | Calls | What keeps an output alive |
|---|---|---|---|
| One actor that knows the whole set | `YxManualBinder.create` | `replaceInputs`, `addInput`, `removeInput` | at least one input in the set resolves to its id |
| The consumers themselves | `YxAutoBinder.create` | `bind<Output>`, `unbind<Output>` | at least one consumer is bound to an input that resolves to its id |

Both `create` factories take `entries:` and an optional `inputEquality:` over the raw `Input`
(default `==`), and return the concrete `YxDefaultManualBinder` / `YxDefaultAutoBinder`.

**Manual binder.** Every input is checked against every entry, so one input may produce outputs of
several types. `replaceInputs` reconciles: it disposes outputs nobody resolves to anymore and
creates the missing ones; the iterable is read when the queued operation starts, not at the call.
`addInput` of an input that is already in the set does nothing. `removeAll()` is
`replaceInputs([])`. Every call returns a `Future` that completes when the operation is done.

`replaceInputs` compares the whole set on every call: it runs the resolvers for every input it gets
and checks every existing output. `addInput` and `removeInput` are single operations with a known
outcome, one input added or removed, so they skip that comparison and are cheaper: `addInput` runs
the resolvers for its input only, `removeInput` runs none. Use them when the app learns about
changes one at a time; use `replaceInputs` when it has the whole set.

**Consumer-driven binder.** `bind<Output>(input)` evaluates only the entry registered for `Output`
and returns the output id the input resolved to (or `null`). The resolver runs at the first bind of
an `(input, Output)` pair, and the result stays fixed until the last matching `unbind`. Calls are
counted per pair; creation and disposal are queued, so `bind` and `unbind` return at once. Binding
an `Output` that has no entry fails an assert in debug and returns `null` in release.

```dart
final binder = YxAutoBinder.create<Order>(entries: [OrderControllerBinding()]);

final id = binder.bind<OrderController>(order.toInput()); // first consumer: queued creation
binder.bind<OrderController>(order.toInput());            // second consumer: shared
await binder.whenIdle();                                  // the controller is created
binder.unbind<OrderController>(order.toInput());          // one left: still alive
binder.unbind<OrderController>(order.toInput());          // last one: queued disposal
```

## Writing a binding

A class that owns its resolver extends `YxResolvingBinding<Input, Output>` and goes into `entries`
as is:

```dart
class OrderControllerBinding extends YxResolvingBinding<Order, OrderController> {
  @override
  OrderController provideOutput(Order input) => OrderController(orderId: input.id);

  @override
  Future<void> initOutput({
    required OrderController output,
    required Order input,
  }) =>
      output.init();

  @override
  Future<void> disposeOutput({
    required OrderController output,
    required Order input,
  }) =>
      output.dispose();

  @override
  YxOutputId? resolve(Order order) => order.id;
}
```

Implement plain `YxBinding<Input, Output>` and build the entry outside when the rule is chosen
where the binding is registered: the same binding with different rules in different binders (a
binder takes one entry per output type), several rules, or after `.transform`:

- `.resolving(resolver)` - one rule;
- `.resolvingAny([r1, r2])` - the first non-null id of several rules;
- `YxBinding<Input, Output>.anonymous(provideOutput: ..., initOutput: ..., disposeOutput: ...)` -
  callbacks instead of a class; `initOutput` and `disposeOutput` take `(output, input)`.

`provideOutput` only creates the object. Keep it fast, synchronous, deterministic and safe: no I/O,
no subscriptions, no timers, nothing that can fail. All real initialization, synchronous or
asynchronous, belongs in `initOutput`, which the binder awaits before it publishes the output.

## Input type adaptation

`.transform<B>(mapper)` turns a `YxBinding<A, Output>` into a `YxBinding<B, Output>`. The binder
passes a `B`, and the mapper, an `A Function(B)`, turns it into the `A` the original binding
expects before each of its lifecycle calls (`provideOutput`, `initOutput`, `disposeOutput`). It
is like `Stream.map`, which turns a `Stream<A>` into a `Stream<B>`, except that the mapper goes
from the new type to the old one: a binding takes inputs instead of producing values. The mapper
runs only inside those lifecycle calls, never in the resolver or in reads.

The result is a plain binding, so the resolver is added after it and takes the new input type:

```dart
ProfileBinding()                                     // YxBinding<ProfileId, ProfileController>
    // "!" is safe: a node without profile_id resolves to null, so no lifecycle call or mapper sees it.
    .transform<RouteNode>((node) => ProfileId(node.arguments['profile_id']!))
    // After transform the input type is RouteNode, so the resolver gets a RouteNode.
    .resolving(
      (node) => node.route == Routes.profile ? node.arguments['profile_id'] : null,
    );
```

`RouteNode` here is the yx_navigation node: its `route` is a `YxRoute`, so it is compared with a
route constant such as `static const profile = YxRoute(id: 'profile')`, never with a string.

## Priority among entries (manual binder only)

`[a, b, c].prioritized()` makes the earliest entry whose resolver returns an id win; the others
yield for that input. `a.prioritizedOver(b)` is `[a, b].prioritized()` and returns the list itself:

```dart
final binder = YxManualBinder.create<Order>(
  entries: AcceptedOrderBinding()
      .resolving((order) => order.isAccepted ? order.id : null)
      .prioritizedOver(OfferBinding().resolving((order) => order.id)),
);
```

When the order becomes accepted, `replaceInputs` disposes its `OfferController` and creates an
`AcceptedOrderController`. Inputs that resolve differently must not be equal by `inputEquality`:
here `Order` compares by all its fields, so the accepted order is a new input.

Why only the manual binder: `YxAutoBinder` creates an output only when a consumer asks for its
type, and `bind<Output>` evaluates the entry of that type alone. Priority suppresses the requested
type, and nobody requested the winner, so it is not created either: the input gets no output.

## Isolation keys

A key helps when it is logically the same order, but it is used in different places with different
state. For example, the support chat and the cart both show order 42, and each needs its own
controller with its own state: keys `'support'` and `'cart'` give two controllers for one order.

```dart
binder.bind<OrderController>(order.toInput());                 // the shared output
binder.bind<OrderController>(order.toScopedInput('support'));  // the support chat's own output
binder.bind<OrderController>(order.toScopedInput('cart'));     // the cart's own output

final privateKey = Object();
binder.bind<OrderController>(order.toScopedInput(privateKey)); // nobody else can join
// ...
binder.unbind<OrderController>(order.toScopedInput(privateKey)); // the same object
```

A key is compared with `==`: consumers that agree on a name share one output, a fresh `Object()`
gives a key nobody can reproduce - keep it, `unbind` and reads by id need the same object. Read an
isolated output with `readOutputById<OrderController>(id, scope: 'support')`. A custom
`inputEquality` stays over the raw value; the binder adds key equality itself.
