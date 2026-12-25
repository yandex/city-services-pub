# yx_binder_flutter: the widgets

Four widgets in two pairs. Recipes and antipatterns are in [recipes.md](recipes.md).

| Widget | What it does |
|---|---|
| `YxAutoBinderProvider<Input>(binder:, child:)` | an `InheritedWidget` that passes a `YxAutoBinder<Input>` down |
| `YxAutoBinderBuilder<Input, Output>(input:, builder:, placeholder:, binder:)` | binds `input` on mount, unbinds on unmount, rebuilds with the output |
| `YxAutoBinderBuilder<Input, Output>.unique(value:, builder:, placeholder:, binder:)` | the same, with a private isolation key owned by its `State` |
| `YxBinderProvider<Input>(binder:, child:)` | an `InheritedWidget` that passes any `YxBinder<Input>` down |
| `YxBinderBuilder<Input, Output>(input:, builder:, placeholder:, binder:)` | reads the output for `input` and rebuilds with it; never binds |

- `builder` is `Widget Function(BuildContext context, Output output)` and gets a non-null output.
- `placeholder` is a `WidgetBuilder`, built only while there is no output; without it the widget
  shows `const SizedBox.shrink()`.
- `binder` is optional. Without it the builder looks up the nearest provider of its pair; with it
  the provider is bypassed, which is how one subtree uses several binders.

## Provider lookup

- `YxAutoBinderProvider.of<Input>(context)` and `YxBinderProvider.of<Input>(context)` throw a
  `StateError` when no provider is found; `maybeOf` returns `null`. Both take `listen:`, `true` by
  default.
- The lookup uses the exact provider type: `YxAutoBinderBuilder<Order, ...>` finds only
  `YxAutoBinderProvider<Order>`, and `YxBinderBuilder` never finds a `YxAutoBinderProvider`. Pass
  `binder:` explicitly to read an auto binder with `YxBinderBuilder`.
- A provider notifies its dependents only when its `binder` changes. Builders that use the provided
  binder then move to the new one.

## YxAutoBinderBuilder step by step

- **Mount.** `bind<Output>(input)` on the binder, then the output is read by the id `bind`
  returned. While the output is missing or still initializing, `placeholder` is shown.
- **The output appears.** The builder rebuilds with it. Outputs are compared by identity, so a fresh
  output that is `==` to the previous one is still picked up.
- **New `input`.** The builder compares the old and new inputs with the binder's `inputEquality`.
  Equal - nothing happens. Different - it unbinds the old input and binds the new one; if the new
  input resolves to the same output, the output is kept with no dispose, no re-init and no
  placeholder in between.
- **New binder** (the `binder` argument or the provider's binder changes) - it unbinds from the old
  binder and binds to the new one. The old output may still be alive when the new one is created:
  different binders do not wait for each other.
- **Unmount.** `unbind<Output>(input)`. The output is disposed if this was its last consumer.
- **The binder is disposed while the builder is mounted** - the builder keeps showing its last
  output, which is already disposed. A binder owned by an ancestor `State` and disposed in its
  `dispose()` does not hit this: Flutter unmounts the children first.

`.unique(value: ...)` builds the input as `YxBindingInput.scoped(value, scope: <private object>)`.
The key lives as long as the `State`, so a new `value` rebinds under the same key, and two `.unique`
builders with the same value get two outputs.

## YxBinderBuilder step by step

- **Mount.** Reads `readOutput<Output>(input)` and subscribes to `readOutputStream<Output>(input)`.
  It does not bind: it reads by the output id its input resolves to, the output type and the
  isolation key, so it shows the output while any input with that id and key keeps it in the
  binder, not necessarily an input equal to its own.
- **The output appears or is removed.** The builder rebuilds; while there is none, `placeholder`
  is shown. The binder removes an output from reads before it starts disposing it, and the builder
  switches to `placeholder` on that update.
- **New `input` or binder.** It resubscribes when the binder changes or when the inputs differ by
  the binder's `inputEquality`.
- **The binder is disposed while the builder is mounted** - the builder shows `placeholder`.
- `Output` may be a common supertype of entries made exclusive with `prioritized()`; the builder
  then shows whichever of them exists.
