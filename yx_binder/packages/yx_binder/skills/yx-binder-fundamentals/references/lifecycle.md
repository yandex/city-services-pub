# yx_binder: lifecycle, errors, tests

How a binder runs its work and what a caller sees at each step. Concepts are in
[overview.md](overview.md); reads are in [reading.md](reading.md).

## The queue

- A binder runs its operations one at a time, in the order of the calls. Overlapping calls are safe:
  two `replaceInputs` never create two outputs for one id.
- Inside one operation the callbacks run in parallel, phase by phase. `replaceInputs` first waits
  for every `disposeOutput` of the outputs it removes, then provides the new outputs and waits for
  every `initOutput`. `addInput` only creates; `removeInput` and the binder's `dispose` only
  dispose.
- Different binders do not wait for each other: an output of one binder may be created before an
  output of another one is disposed. If two outputs must not hold the same resource at once, let
  the resource count its users, or `await oldBinder.dispose()` before switching to a new binder.
- `YxAutoBinder` updates its counters synchronously inside `bind` and `unbind` and queues only the
  creation and the disposal. Unbinding an input and binding one that resolves to the same output
  before the queued release runs (for example, in the same frame) keeps the output.

## When an output appears and disappears

| Moment | What happens |
|---|---|
| An input that resolves to a new id arrives | `provideOutput`, then `initOutput`, with the creation input |
| While `initOutput` runs | reads return `null` for that output |
| `initOutput` completes | the output is published; in a manual operation, once every init of that operation has settled |
| The last input or consumer of the id is gone | the output is removed from reads first, then `disposeOutput` runs; the next operation waits for it |

The creation input is the one that caused the output to be created. `disposeOutput` gets it too,
even if that input was removed earlier while another input kept the output alive. Later inputs with
the same id share the output and are not passed to it.

## Errors

- A synchronous throw and a failed `Future` from a lifecycle callback are handled alike.
- **`provideOutput` throws** - nothing is published for that id, but the inputs that resolved to it
  stay in the binder. Which calls try again depends on the binder:
  - `YxManualBinder`: `addInput` of an input that is not in the set yet and resolves to that id
    tries again with that input. Every `replaceInputs` tries again too, even with the same set: it
    creates each missing output whose id still has an input. `addInput` of an input already in the
    set does nothing and `removeInput` never creates, so the input that failed gets another
    attempt only through `replaceInputs`, or through `removeInput` and then `addInput`.
  - `YxAutoBinder`: a new consumer tries again with its input: `bind` of an input that is not bound
    yet for this output type, or of an input whose consumers of this type have all unbound.
    `bind` of an input that is already bound only counts one more consumer and does not retry.
- **`initOutput` throws** - a usage error. The output is still published and is disposed with its
  input, and nothing tells readers that its initialization failed. If initialization can fail (I/O,
  a computation, anything), handle the failure inside `initOutput` or the object itself, for
  example as an error state the object exposes.
- **`disposeOutput` throws** - the output is removed anyway; the binder does not retry, so clean up
  defensively inside it.
- Inside one operation, a failed callback does not stop the others. The operation fails with the
  first error; the rest go to the caller's zone as uncaught errors. A failed operation does not
  block the next one.
- **Where the error surfaces.** A manual call returns a `Future` that fails with it. `bind` and
  `unbind` return no future, so their creation and disposal errors go to the zone `bind` or
  `unbind` was called in.
- **A resolver throws** - that is a bug in the resolver. `addInput` and `replaceInputs` fail before
  the binder state changes; `bind` reports the error to the current zone, keeps the consumer
  without an output and returns `null`.

## dispose

`dispose()` is declared on `YxDefaultManualBinder` and `YxDefaultAutoBinder`, not on the
`YxManualBinder` and `YxAutoBinder` interfaces.

- The manual binder waits for queued operations, then disposes every output.
- The consumer-driven binder skips creations still in the queue and disposes the remaining outputs
  in parallel.
- Repeated calls wait for the same disposal; if it fails, every caller gets the original error.
- Afterwards `bind` reports a `StateError` to the current zone and returns `null`, `unbind` does
  nothing, and `addInput`, `removeInput` and `replaceInputs` return a `Future` that fails with a
  `StateError`. Output streams see a final state with no outputs and then close.

## whenIdle and tests

`whenIdle()` completes when every operation requested before the call has finished, and `dispose`
too if it has started by then. It does not rethrow errors. It is declared on the default classes
only, so a test keeps the concrete type:

```dart
late YxDefaultAutoBinder<Order> binder;

setUp(() => binder = YxAutoBinder.create<Order>(entries: [OrderControllerBinding()]));
tearDown(() => binder.dispose());

test('creates the controller once the queue is idle', () async {
  binder.bind<OrderController>(order.toInput());
  expect(binder.outputs.readOutput<OrderController>(order.toInput()), isNull); // queued

  await binder.whenIdle();
  expect(binder.outputs.readOutput<OrderController>(order.toInput()), isNotNull);
});
```

- Use `whenIdle()` instead of `Future.delayed(Duration.zero)`, which does not wait for an
  `initOutput` that waits for a timer or IO.
- For the manual binder, awaiting the call itself is enough; it also rethrows the error of that
  call, which `whenIdle()` does not.
- Inside `initOutput` or `disposeOutput`, never await anything that waits for the queue of the same
  binder: `whenIdle()`, `dispose()`, `addInput`, `removeInput` or `replaceInputs`. The running
  callback is part of an operation they wait for, so they never complete. `bind` and `unbind` do
  not wait: they return at once, and the work they queue runs after the current operation.
