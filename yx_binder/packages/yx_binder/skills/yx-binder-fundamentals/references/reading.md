# yx_binder: reading outputs

Every binder exposes `outputs`, a `YxBindingOutputReadable<Input>`. Hand it, or the binder behind
the `YxBinder` interface, to code that only reads. When outputs appear and disappear is in
[lifecycle.md](lifecycle.md).

## The methods

| Read | Now | As a stream |
|---|---|---|
| The output for an input (re-runs the resolver) | `readOutput<T>(input)` | `readOutputStream<T>(input)` |
| The output under an id, optionally under an isolation key (no resolver) | `readOutputById<T>(id, scope: key)` | `readOutputStreamById<T>(id, scope: key)` |
| Every output of a type, across all keys | `readAllOutputs<T>()` | `readAllOutputStream<T>()` |
| Input to output, for every output of a type | `readRawOutputs<T>()` | `readRawOutputStream<T>()` |

- `readOutputById` without `scope` reads the shared output; an isolated one needs its key.
- In `readRawOutputs` an output is listed under its creation input, even after that input is gone
  while another one keeps the output alive. Distinct isolation keys are distinct map keys.

## Streams do not replay the current value

The streams do not start with the current value. Read it synchronously first, then listen:

```dart
var controller = binder.outputs.readOutputById<OrderController>('42');
final subscription = binder.outputs
    .readOutputStreamById<OrderController>('42')
    .where((next) => !identical(next, controller))
    .listen((next) => controller = next);
```

- `readOutputStream` and `readOutputStreamById` emit when the output instance changes, compared by
  identity; `null` means the output is gone or not created yet. The first event comes on any change
  of the binder and may repeat the instance already read, hence the `identical` check above.
- `readAllOutputStream` and `readRawOutputStream` emit on every change of the binder's outputs,
  also when the outputs of this type stay the same.
- After the binder is disposed the streams close.

## Which outputs a type reads

- **An entry's own output type** in a single read (`readOutput`, `readOutputById` and their
  streams) reads only that entry. A consumer of `OrderController` never gets an output of another
  entry, even under the same id. Bulk reads (`readAllOutputs`, the raw maps and their streams)
  filter by type instead, so they also return outputs of entries whose type is a subtype of it.
- **Any other type**, usually a common supertype of entries made exclusive with `prioritized()`,
  reads the one output of that type under the id or for the input. If several match, debug builds
  fail an assert and release builds return the first in registration order.
- **Raw maps** have one entry per output, keyed by its creation input. If the type matches outputs
  of several entry types for one input, debug builds fail an assert; use `readAllOutputs` for such
  types.

```dart
abstract interface class OrderStage {}

class OfferController implements OrderStage {}

class AcceptedOrderController implements OrderStage {}

// The entries of the two controllers are exclusive through prioritizedOver,
// so an order has at most one of them.
final stage = binder.outputs.readOutputById<OrderStage>('A');
```
