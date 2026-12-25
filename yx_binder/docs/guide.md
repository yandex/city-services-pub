# yx_binder guide

The full reference. For the problem the package solves and a quick start, see the
[README](../packages/yx_binder/README.md); for short task-oriented recipes, see the [Cookbook](cookbook.md).

## Concepts

| Term | Meaning |
| --- | --- |
| **Input** | A value an output is created for: an order, a room id, a route node or anything else the output depends on. Passed as a `YxBindingInput<Input>` (`value.toInput()`). |
| **Output** | The object the binder owns for an input: a controller, a session, a DI scope. Any object type. |
| **Binding** | `YxBinding<Input, Output>`: how to create (`provideOutput`), initialize (`initOutput`) and dispose (`disposeOutput`) one output. |
| **Resolver** | Maps an input to an **output id** (`YxOutputId`), or to `null` for "no output". Inputs with the same id share one output. |
| **Entry** | A binding plus its resolver (`binding.resolving(...)`, or a `YxResolvingBinding`). A binder takes a list of entries, one per output type. |
| **Binder** | Owns the outputs and keeps them in sync with the inputs: `YxDefaultAutoBinder` or `YxDefaultManualBinder`. |
| **Isolation key** | The optional `scope` of a `YxBindingInput`: equal inputs with different keys get separate outputs. |

## Choosing a binder

| What decides which inputs exist | Binder | Calls |
| --- | --- | --- |
| The consumers themselves: features or services that need the object | `YxAutoBinder.create` (`YxDefaultAutoBinder`) | `bind` / `unbind` |
| One actor that knows the whole set: a list of orders, open documents | `YxManualBinder.create` (`YxDefaultManualBinder`) | `replaceInputs`, `addInput`, `removeInput` |

### Consumer-driven binder

`YxDefaultAutoBinder` counts the consumers of every output: the first `bind` queues creating and
initializing the output, and the `unbind` of its last consumer queues disposing it. Each task checks
when it runs whether the output is still needed, so a quick `bind` and `unbind` may create nothing,
and a new `bind` before the disposal keeps the same output. Consumers whose inputs resolve to the
same id under the same isolation key share one output even if the inputs differ; each consumer
unbinds with an input equal to the one it bound with. Use it when multiple consumers share the same object and
should keep it alive together - see the
[README](../packages/yx_binder/README.md#-when-consumers-decide).

### Manual-driven binder

`YxDefaultManualBinder` does the opposite: the app pushes the current input set, and the binder
reconciles - disposes stale outputs and creates new ones. All mutations run through an internal
FIFO task queue, so overlapping async calls are safe. `replaceInputs` reads the iterable when its
operation runs, not when it is called: if the source collection can change before that, pass a copy
(`.toList()`).

```dart
final binder = YxManualBinder.create<Order>(
  // EqualityBy comes from package:collection.
  inputEquality: EqualityBy((order) => order.id),
  entries: [OrderControllerBinding()],
);

// Full reconciliation.
await binder.replaceInputs(currentOrders.map((o) => o.toInput()));

// Or incremental.
await binder.addInput(order.toInput());
await binder.removeInput(order.toInput());

// Read the output.
final controller = binder.outputs.readOutputById<OrderController>(orderId);
```

## Lifecycle order

A binder runs its operations one at a time, in the order of the calls. Outputs of one operation
are created and disposed in parallel, phase by phase: `replaceInputs` first waits for every
`disposeOutput` of the outputs it removes, then creates the new outputs and waits for every
`initOutput`. A removed output disappears from reads before its `disposeOutput` starts. Different
binders do not wait for each other: an output of one binder may be created before an output of
another one is disposed.

Once `dispose()` is called, a binder takes no new operations: `replaceInputs`, `addInput` and
`removeInput` fail with a `StateError`, and `bind` reports one to the caller's zone and returns
`null`. `whenIdle()` and repeated `dispose()` calls still wait for the disposal.

If two outputs must not hold the same resource (a socket subscription, a camera) at the same time,
either let the resource count its users, or `await oldBinder.dispose()` before switching to a new
binder.

### Errors

A failed operation does not block the next one in the queue. Inside one operation, a failed callback
does not stop the rest: other outputs are still created and disposed.

- **Resolver.** If a resolver throws, `replaceInputs` and `addInput` fail before they change
  anything. `bind` reports the error to the caller's zone and returns `null`; the consumer is still
  counted, so unbind it as usual.
- **`provideOutput`.** If it throws, that output is not created; outputs of other entries for the
  same input are not affected. The binder tries again only when a later operation needs that id: a
  `replaceInputs` whose set still resolves to it, `addInput` with an input the binder does not hold
  yet, or `bind` of an input that has no consumers of this output type: it was never bound for this
  type, or all of them have unbound.
- **`initOutput`.** A failure here is a usage error. If initialization can fail (I/O, a
  computation, anything), handle the failure inside `initOutput` or the output itself, for example
  as an error state the output exposes. If an error still escapes, the output is published anyway,
  nothing tells readers that its initialization failed, and it stays owned by the binder until no
  input needs it anymore.

`replaceInputs`, `addInput` and `removeInput` fail with the first error; the others go to the
caller's zone. `bind` and `unbind` return no future, so errors of resolvers and callbacks they
start go to the caller's zone.

## Bindings that own their resolver

When a binding always resolves inputs the same way, skip the separate `.resolving(...)` wrapper and
implement both contracts in a single class by extending `YxResolvingBinding<Input, Output>`:

```dart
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

// Used directly as an entry - no `.resolving(...)` needed.
YxManualBinder.create<Order>(entries: [OrderControllerBinding()]);
```

Use `YxResolvingBinding` when the resolving rule belongs to the binding itself; use `YxBinding` +
`.resolving(...)` when the rule is chosen where the binding is registered: the same binding with
different rules in different binders, or after `.transform`. A binder takes one entry per output
type, so it cannot hold the same binding twice. `YxBinding` is an interface: a plain binding
`implements` it and gets its resolver from `.resolving(...)` when it is registered.

## Resolver contract

A resolver must be stable for the binder's lifetime. Inputs equal by `inputEquality` must resolve to
the same id or both to `null`. A resolver has no side effects and does not read mutable external
state. The binder keeps the id it resolved when the input was added or bound (`replaceInputs`
resolves its whole set again), but a read by input runs the resolver again: if the newly resolved
id differs, the read misses an output that is still bound (outputs are still disposed correctly).

To turn an output on and off with a feature flag, bind / add the input only while the flag is on -
for example, build the consumer widget only when the flag is enabled:

```dart
if (featureFlags.isEnabled('new_feature'))
  YxAutoBinderBuilder<Order, OrderController>(input: order.toInput(), builder: ...),
```

## Priority among entries

`.prioritized()` / `.prioritizedOver(fallback)` gives first-match-wins semantics: earlier entries in
the list take priority when multiple resolvers would match the same input.

```dart
entries: AcceptedOrderBinding()
    .resolving((order) => order.isAccepted ? order.id : null)
    .prioritizedOver(
      OfferBinding().resolving((order) => order.id),
    ),
```

If `AcceptedOrderBinding` matches, `OfferBinding` automatically yields for that input.

> **Note:** priority must **not** be used with `YxDefaultAutoBinder`. Each `bind` call evaluates
> only the single entry for the requested output type, so cross-entry priority checks would suppress
> a match without creating the higher-priority output. Priority needs `YxDefaultManualBinder`.

## Input type adaptation

`.transform<NewInput>(mapper)` wraps a `YxBinding<Transformed, Output>` as
`YxBinding<Input, Output>` by mapping every lifecycle call through `Input → Transformed`:

```dart
ProfileBinding()                            // YxBinding<ProfileId, ProfileController>
    .transform<RouteNode>(
      (node) => ProfileId(node.arguments['profile_id']!),
    )                                       // YxBinding<RouteNode, ProfileController>
    .resolving(
      (node) => node.route == Routes.profile
          ? node.arguments['profile_id']
          : null,
    )
```

## Reactive output access

Every binder exposes an `outputs` getter implementing `YxBindingOutputReadable<Input>`. Synchronous
getters return the current value. Streams do not replay it: read the value synchronously first,
then listen. `readOutputStream` and `readOutputStreamById` emit when the output changes; their first
event may repeat the value that was just read. `readAllOutputStream` and `readRawOutputStream` emit
on every change of the binder's outputs, even if the outputs of the requested type stay the same.

```dart
// Synchronous.
binder.outputs.readOutput<OrderController>(order.toInput());
binder.outputs.readOutputById<OrderController>('42');
binder.outputs.readAllOutputs<OrderController>();
binder.outputs.readRawOutputs<OrderController>();   // Map<YxBindingInput, Output>

// Reactive.
binder.outputs.readOutputStream<OrderController>(order.toInput());
binder.outputs.readOutputStreamById<OrderController>('42');
binder.outputs.readAllOutputStream<OrderController>();
binder.outputs.readRawOutputStream<OrderController>();
```

`*ById` variants take the raw `YxOutputId` plus an optional `scope` - they bypass the resolver and
look up the output directly.

`Output` can also be a supertype of entry output types, for example a common base of entries made
exclusive with `prioritized()`. Single-output reads (`readOutput*`) then return the one output of
that type; debug builds fail an assert if several match. An entry's own output type reads only that
entry. `bind<Output>` and `YxAutoBinderBuilder<Input, Output>` need an entry registered for
`Output` itself: for a type without its own entry, debug builds fail an assert, and release builds
return `null` without creating anything (a `YxAutoBinderBuilder` keeps showing its placeholder).

A raw map has one entry per output, keyed by the input the output was created for. Inputs that
share the output have no entries of their own, and the key stays even after that input is removed
while others keep the output. If the requested type matches outputs of several entry types for one
input (a supertype, or an entry type that another entry type extends), the map keeps only one of
them: it has one key per input. Debug builds fail an assert; use `readAllOutputs` for such types.

## Waiting for queued operations

`YxDefaultAutoBinder.whenIdle()` and `YxDefaultManualBinder.whenIdle()` complete when every
operation requested before the call has finished. Later operations are not awaited, except for
`dispose` if it has started by then. Errors keep their usual path and are not rethrown by
`whenIdle`. Do not await it inside `initOutput` or `disposeOutput` of the same binder: the running
callback is part of an operation it waits for, so it never completes. Use it in tests instead of
`Future.delayed(Duration.zero)`, which does not wait for an init that waits for a timer or IO:

```dart
binder.bind<OrderController>(order.toInput());
await binder.whenIdle();
expect(binder.outputs.readOutput<OrderController>(order.toInput()), isNotNull);
```

## Isolation keys (scope)

By default, two consumers that pass equal inputs share the same output: this is the
`value.toInput()` case. To isolate the outputs of otherwise-equal inputs, add an
**isolation key** (the `scope` parameter):

```dart
binder.bind<OrderController>(order.toInput());                  // shared
binder.bind<OrderController>(order.toScopedInput('support'));   // its own output
binder.bind<OrderController>(order.toScopedInput('history'));   // another own output
```

A key is any object compared with `==` and `hashCode`; do not change a key while an input uses it.
Two consumers that agree on a name (for example a `String`) share the output, consumers with
different keys get independent outputs. A fresh `Object()` gives a
key nobody else can reproduce. Reading by id can target a specific key:

```dart
binder.outputs.readOutputById<OrderController>('42');                     // shared output
binder.outputs.readOutputById<OrderController>('42', scope: 'support');   // its own output
```

A custom `inputEquality` keeps operating on the raw `Input` value - the binder composes it with key
equality internally, so callers never deal with the wrapper inside their own equality logic.

## Anonymous bindings

For quick, callback-based bindings without a full class:

```dart
YxBinding<String, MyController>.anonymous(
  provideOutput: (input) => MyController(input),
  initOutput: (output, input) => output.init(),
  disposeOutput: (output, input) => output.dispose(),
)
```

## Architecture

### Manual-driven (`YxDefaultManualBinder`)

```mermaid
graph LR
    subgraph binder["yx_binder"]
        Binder["YxDefaultManualBinder‹Input›"]
        EntryA["YxBinderEntry‹Input›\n(resolver + binding A)"]
        EntryB["YxBinderEntry‹Input›\n(resolver + binding B)"]
        BindingA["YxBinding‹Input, A›"]
        BindingB["YxBinding‹Input, B›"]
    end

    subgraph actors["actors"]
        Actor["Actor"]
        Consumer["Consumer"]
    end

    Actor -->|"addInput / removeInput\nreplaceInputs"| Binder
    Binder -->|"evaluates"| EntryA
    Binder -->|"evaluates"| EntryB
    EntryA -->|"delegates"| BindingA
    EntryB -->|"delegates"| BindingB
    Binder -->|"outputs.readOutput\noutputs.readOutputStream"| Consumer
```

### Consumer-driven (`YxDefaultAutoBinder`)

```mermaid
graph LR
    subgraph binder["yx_binder"]
        Binder["YxDefaultAutoBinder‹Input›"]
        EntryA["YxBinderEntry‹Input›\n(resolver + binding A)"]
        EntryB["YxBinderEntry‹Input›\n(resolver + binding B)"]
        BindingA["YxBinding‹Input, A›"]
        BindingB["YxBinding‹Input, B›"]
    end

    subgraph consumers["consumers"]
        ConsumerA["Consumer A"]
        ConsumerB["Consumer B"]
    end

    ConsumerA -->|"bind / unbind"| Binder
    ConsumerB -->|"bind / unbind"| Binder
    Binder -->|"evaluates"| EntryA
    Binder -->|"evaluates"| EntryB
    EntryA -->|"delegates"| BindingA
    EntryB -->|"delegates"| BindingB
    Binder -->|"outputs.readOutput\noutputs.readOutputStream"| ConsumerA
    Binder -->|"outputs.readOutput\noutputs.readOutputStream"| ConsumerB
```

Entries are registered **one per output type**.
