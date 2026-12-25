---
name: yx-binder-flutter-fundamentals
description: >
  Apply the yx_binder_flutter rules when Flutter widgets tie an object's lifetime to the widget tree through yx_binder. Trigger in any of these cases: (1) the user names yx_binder_flutter, YxAutoBinderBuilder, YxAutoBinderBuilder.unique, YxBinderBuilder, YxAutoBinderProvider or YxBinderProvider; (2) the code imports package:yx_binder_flutter; (3) the user asks how to create an object when a screen opens and dispose it when the screen closes, or how several screens with the same input share one object, in an app built on yx_binder.
  Do NOT apply to binders, bindings and resolvers used without widgets - that is the yx-binder-fundamentals skill - or to general Flutter questions about Provider, InheritedWidget or the State lifecycle when no yx_binder code is involved.
license: MIT
---

# yx_binder_flutter: an object's lifetime tied to the widget tree

A screen opens and its object is created; the screen closes and the object is disposed. Screens with
the same input share one object until the last of them is gone. The widgets only bind, read and
rebuild; binders, bindings and their lifecycle rules come from `yx_binder`.

An object of one screen that nobody shares does not need the package: create it in `initState` and
dispose it in `dispose` of that screen's `State`.

## Principles (cheat sheet)

Details are in the references below; read the one that matches the question.

1. **Provider at the top, builder where the object is used.** `YxAutoBinderProvider` and
   `YxBinderProvider` only pass a binder down the tree. They neither create nor dispose it: create
   the binder where its lifetime is owned, for example a `State`, and call `dispose()` there.
2. **Pick the pair by who drives the set.** `YxAutoBinderBuilder` binds on mount and unbinds on
   unmount, so the mounted builders keep the object alive. `YxBinderBuilder` only reads: other code
   drives a manual binder through `replaceInputs`, and the builder follows.
3. **Equal inputs share one object.** Two screens of the same order get one controller, disposed
   when the last of their builders unmounts. A builder replaced in the same frame by one with the
   same input keeps the object.
4. **Isolation is explicit.** `order.toScopedInput('details')` shares only between builders with
   that key; `YxAutoBinderBuilder.unique(value: order, ...)` gives one widget an object nobody else
   can join.
5. **The builder callback gets the object once its `initOutput` has finished.** Until then
   `placeholder` is shown, an empty `SizedBox` by default. An input that resolves to no output
   keeps the placeholder. The placeholder does not mark a failed initialization: an output whose
   `initOutput` threw is published all the same. A throwing `initOutput` is a usage error. If
   initialization can fail (I/O, a computation, anything), handle the failure inside `initOutput`
   or the object itself, and let the object expose it.
6. **The builder rebuilds when the object changes, not when its state does.** Listen to the
   object's own notifiers or streams inside `builder`.
7. **Import both packages.** `yx_binder_flutter` does not re-export `yx_binder`; bindings and
   `toInput()` come from `package:yx_binder/yx_binder.dart`, so list `yx_binder` in
   `dependencies` too. That also makes the `yx-binder-fundamentals` skill available to
   `dart run skills@ get` (version 1.0 or newer of the skills CLI).

## References index - topic to file

| Topic | File |
|---|---|
| The four widgets, their parameters, provider lookup, input and binder changes, a disposed binder | `references/widgets.md` |
| Recipes: an object per screen, shared screens, a list driven by a manual binder, isolation; yx_binder_flutter versus yx_scope_flutter; ten antipatterns | `references/recipes.md` |

## Beyond this skill

Binders, bindings, resolvers, the queue, errors and tests are the `yx-binder-fundamentals` skill,
shipped in the `yx_binder` package. Install it with `fvm dart run skills@ get --agent <your agent>`;
the CLI scans only direct dependencies, so `yx_binder` has to be in `pubspec.yaml`, not only
`yx_binder_flutter`.

When the object is a yx_scope scope, the `yx-scope-fundamentals` skill covers the scope itself.
