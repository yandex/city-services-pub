---
name: yx-binder-fundamentals
description: >
  Apply the yx_binder rules when working with Dart or Flutter code that uses the yx_binder package. Trigger in any of these cases: (1) the user names yx_binder, YxBinding, YxResolvingBinding, YxBinderEntry, YxManualBinder, YxAutoBinder, YxDefaultManualBinder, YxDefaultAutoBinder, YxBindingInput or YxOutputId; (2) the code imports package:yx_binder; (3) the user asks how to keep one object - a controller, a session, a DI scope - per item of a changing set such as orders, chats or route nodes, or how several consumers share one object until the last of them leaves, in an app built on this package.
  Do NOT apply to a single object with a fixed lifetime, or to general dependency injection and state management questions, when no yx_binder code is involved. Questions about the Flutter widgets alone (YxAutoBinderBuilder, YxBinderBuilder, the providers) belong to the yx-binder-flutter-fundamentals skill.
license: MIT
---

# yx_binder: one object per input

A binder owns a set of objects (outputs) and keeps it in sync with a set of inputs. A binding says
how to create, initialize and dispose one output; a resolver maps an input to an output id. Inputs
with the same id share one output, and the output is disposed when no input needs it anymore.

## Principles (cheat sheet)

Details are in the references below; read the one that matches the question, not all four.

1. **Choose the binder by who knows the set.** One actor that knows the whole set pushes it to
   `YxManualBinder.create` through `replaceInputs`, `addInput` and `removeInput`. Consumers that
   each need one object call `bind` and `unbind` on `YxAutoBinder.create`; the output lives until
   the last of them unbinds.
2. **Resolve to a stable id, not to the whole object.** `resolve(order) => order.id` keeps the
   controller when the same order comes back with new fields. The resolver is pure: inputs equal by
   the binder's `inputEquality` resolve to the same id, `null` means "no output", and it never reads
   flags or other mutable state.
3. **An output does not follow its input.** It is created with the input of the operation that
   created it (under `YxAutoBinder`, the queued creation of a consumer that is still bound when it
   runs) and is not told about later inputs with the same id. Deliver updates to it another way.
4. **Everything is queued; reads are snapshots.** Operations run one at a time, in call order. An
   output becomes readable only after its `initOutput` completes and disappears before its
   `disposeOutput` starts. Streams do not replay the current value: read it synchronously, then
   listen.
5. **Inputs are found by equality, not by id.** `removeInput` and `unbind` look the input up by
   the binder's `inputEquality`. With the default `==` of an input type that compares all fields,
   an input whose fields changed since the binder last got it is not found, and its output stays
   alive; an `inputEquality` that compares by id, such as `EqualityBy((Order order) => order.id)`,
   finds it.
6. **Priority is for the manual binder only.** Under `YxAutoBinder`, `prioritizedOver` and
   `prioritized()` suppress a match without creating the higher-priority output.
7. **Whoever creates the binder disposes it.** `dispose()` and `whenIdle()` exist on
   `YxDefaultManualBinder` and `YxDefaultAutoBinder`, which `create` returns, not on the
   interfaces: keep the concrete type where the binder is owned and hand out the interface.

## References index - topic to file

| Topic | File |
|---|---|
| Concepts, when the package is needed, choosing a binder, bindings and entries, `.transform`, priority, isolation keys | `references/overview.md` |
| The queue, when outputs appear and disappear, errors, `dispose`, `whenIdle` in tests | `references/lifecycle.md` |
| Reading outputs: by input, by id, all of a type, raw maps, streams, supertypes | `references/reading.md` |
| Recipes: a collection, a shared object, two kinds of object, routes, a DI scope per input, your own entry modifier; antipatterns | `references/recipes.md` |

## Beyond this skill

This skill covers the package itself. The Flutter widgets that bind on mount and unbind on unmount
ship in `yx_binder_flutter` with their own skill, `yx-binder-flutter-fundamentals`. Install it with
`fvm dart run skills@ get --agent <your agent>` when the project depends on that package directly.

yx_binder is part of the yx_architecture family but does not depend on the other packages. When an
output is a yx_scope scope holder or owns a yx_state manager, the `yx-scope-fundamentals` and
`yx-state-fundamentals` skills cover their side; how the pieces fit into the layers of an
application is the `yx-architecture` skill at
https://github.com/yandex/city-services-pub/tree/main/yx_architecture.
