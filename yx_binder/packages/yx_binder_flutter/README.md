# yx_binder_flutter

*Inputs in, outputs out. That simple.*

**Glue between Flutter and [yx_binder](../yx_binder/README.md): ties an object's
lifecycle to the widget tree.**

A screen opens, its object (a controller, a session, a DI scope) is created; the screen closes, the
object is disposed. Several screens with the same input share one object, and it lives until the
last of them is gone. If you are new to yx_binder, start with its
[README](../yx_binder/README.md): it shows the problem and when you do not need the
package.

---

## 🚀 Quick Start

### Consumer-driven: output tied to a screen

The most common scenario: a screen opens, an output is created; the screen closes, the output is
disposed. The example uses the same `OrderController` and binding as the [yx_binder
README](../yx_binder/README.md#-the-problem).

```dart
import 'package:flutter/material.dart';
import 'package:yx_binder/yx_binder.dart';
import 'package:yx_binder_flutter/yx_binder_flutter.dart';

// 1. Describe how to create, init and dispose the output.
class OrderControllerBinding extends YxResolvingBinding<Order, OrderController> {
  @override
  OrderController provideOutput(Order order) => OrderController(orderId: order.id);

  @override
  Future<void> initOutput({required OrderController output, required Order input}) =>
      output.init();

  @override
  Future<void> disposeOutput({required OrderController output, required Order input}) =>
      output.dispose();

  @override
  YxOutputId? resolve(Order order) => order.id;
}

// 2. Create an auto-binder and provide it above the routes that need it.
final binder = YxAutoBinder.create<Order>(
  entries: [OrderControllerBinding()],
);

void main() => runApp(
      MaterialApp(
        builder: (context, child) => YxAutoBinderProvider<Order>(
          binder: binder,
          child: child ?? const SizedBox.shrink(),
        ),
        home: const OrderListScreen(),
      ),
    );

// 3. Consume the output on a screen: it is created on mount and disposed
//    on unmount automatically.
class OrderScreen extends StatelessWidget {
  const OrderScreen({required this.order, super.key});

  final Order order;

  @override
  Widget build(BuildContext context) {
    return YxAutoBinderBuilder<Order, OrderController>(
      input: order.toInput(),
      // Shown until the controller's `initOutput` completes, also when it fails.
      placeholder: (_) => const Text('Loading...'),
      builder: (_, controller) => OrderView(controller: controller),
    );
  }
}
```

That's it for the common case: **provider at the top, builder at the consumption point**. The
output stays alive as long as at least one builder bound to it is mounted and the binder is not
disposed.

> Inputs are passed as a [`YxBindingInput<Input>`](../yx_binder/) wrapper.
> Use `value.toInput()` for the default shared behavior, or
> `value.toScopedInput('name')` to isolate the output by an isolation key
> (not related to yx_scope scopes). See [Isolation keys (scope)](#-isolation-keys-scope) below.

## 🔧 Features

### Manual-driven flow

When an external actor owns the set of inputs and widgets only **read** outputs, use
`YxBinderProvider` + `YxBinderBuilder`:

```dart
final binder = YxManualBinder.create<Order>(
  entries: [OrderControllerBinding()],
);

// The actor controls the input set, for example on every update of the orders.
binder.replaceInputs(orders.map((order) => order.toInput()));

YxBinderProvider<Order>(
  binder: binder,
  child: YxBinderBuilder<Order, OrderController>(
    input: order.toInput(),
    placeholder: (_) => const Text('Loading...'),
    builder: (_, controller) => OrderView(controller: controller),
  ),
)
```

```mermaid
graph LR
    Actor -->|writes inputs| YxBinder -->|notifies| YxBinderBuilder
```

### Consumer-driven flow

Widgets themselves drive the output lifecycle via `bind` / `unbind`.
The output is created on the **first** bind and disposed on the **last** unbind.
When a builder's input changes to one that resolves to the same output, the
output is kept as is: no dispose, no re-init, no placeholder in between.
Switching to another binder, or replacing the builder with a new one, does
not wait for the old output to be disposed (see
[Lifecycle order](../../docs/guide.md#lifecycle-order) in `yx_binder`).

```mermaid
graph LR
    YxAutoBinderBuilder -->|bind / unbind| YxAutoBinder -->|notifies| YxAutoBinderBuilder
```

### Explicit binder passing

Both builders accept an explicit `binder` parameter - useful when you need
more than one binder in the tree or want to bypass the provider lookup:

```dart
YxAutoBinderBuilder<Order, OrderController>(
  binder: myBinder,
  input: order.toInput(),
  builder: (_, controller) => OrderView(controller: controller),
)
```

### Placeholder while initializing

While the output is missing or still initializing, `placeholder` is shown
(defaults to `SizedBox.shrink()`):

```dart
YxAutoBinderBuilder<Order, OrderController>(
  input: order.toInput(),
  placeholder: (_) => const CircularProgressIndicator(),
  builder: (_, controller) => OrderView(controller: controller),
)
```

## 🔒 Isolation keys (scope)

By default, two consumers that bind to **equal** inputs share the same
output instance. That's the right behavior for things like "the controller
of order 42": every screen that opens order 42 sees the same controller.

To give a consumer its own output for an equal input, use a named isolation key
or `YxAutoBinderBuilder.unique`:

### Named key: share by intent, not by value

When a group of consumers needs an isolated output even though their input
values match other unrelated consumers, give them an explicit isolation key
(any object compared with `==`, e.g. a name):

```dart
YxAutoBinderBuilder<Order, OrderController>(
  input: order.toScopedInput('details'),
  builder: (_, controller) => OrderDetails(controller: controller),
);

YxAutoBinderBuilder<Order, OrderController>(
  input: order.toScopedInput('preview'),
  builder: (_, controller) => OrderPreview(controller: controller),
);
```

Both builders use the same `order`, but `'details'` and `'preview'`
are different keys, so each gets its own `OrderController`
instance. Two builders that both pass `'details'` would share - that's
how you opt into sharing within a key.

### `.unique`: one widget, one private key

When a single widget needs an output that nobody else can join, use the
named constructor `YxAutoBinderBuilder.unique`:

```dart
YxAutoBinderBuilder<Order, OrderController>.unique(
  value: order,
  builder: (_, controller) => OrderPreview(controller: controller),
);
```

The builder owns a private isolation key, compared by identity and
tied to the lifetime of its `State`. Two `.unique` builders pointing at the same `order` each
get their own `OrderController`, both torn down on widget
disposal. This removes the need to invent and route a fresh id (UUID,
counter, etc.) just to obtain isolation.

## 🧩 Widget reference

| Widget                          | Purpose                                                                                          |
| ------------------------------- | ------------------------------------------------------------------------------------------------ |
| `YxBinderProvider`              | `InheritedWidget` propagating a `YxBinder<Input>` down the tree.                                 |
| `YxAutoBinderProvider`          | `InheritedWidget` propagating a `YxAutoBinder<Input>` down the tree.                             |
| `YxBinderBuilder`               | Subscribes to an output and rebuilds on changes (read-only).                                     |
| `YxAutoBinderBuilder`           | Calls `bind` on mount / `unbind` on dispose; keeps the output alive.                             |
| `YxAutoBinderBuilder.unique`    | Same as above, but owns a private isolation key tied to its `State` - output is isolated to this widget. |

Provider lookup:

- `YxBinderProvider.of<Input>(context)`
- `YxAutoBinderProvider.of<Input>(context)`

## 📚 Examples

See the [example](example/) directory for full runnable samples:

- [`auto_binder_builder_example.dart`](example/lib/auto_binder_builder_example.dart)
  - consumer-driven, outputs tied to pushed screens.
- [`binder_builder_example.dart`](example/lib/binder_builder_example.dart)
  - manual-driven, an external actor manages the input set.

## Agent skill

This package ships an [Agent Skill](https://agentskills.io/specification) called
`yx-binder-flutter-fundamentals`: the rules an AI coding agent needs to use the widgets of this
package. The binder itself is covered by `yx-binder-fundamentals`, which ships in
[yx_binder](../yx_binder/README.md). Both install into a project that lists both packages as direct
dependencies:

```sh
fvm dart run skills@ get --agent <claude|codex|cursor|copilot|cline|opencode|antigravity|generic>
```

The command comes from the [Dart skills CLI](https://dart.dev/ai/package-skills)
([announcement](https://dart.dev/blog/skills-cli-1-0-bundle-and-distribute-ai-agent-skills-for-your-packages))
and needs version 1.0 or newer of that CLI. Only direct dependencies are scanned.
