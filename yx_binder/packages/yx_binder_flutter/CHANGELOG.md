## 2.0.0

* Added the `yx-binder-flutter-fundamentals` agent skill under `skills/`.
* `YxAutoBinderBuilder.unique` uses a private scope object instead of
  `State.hashCode`, which could collide between two live builders.
* `YxAutoBinderBuilder`: switching the input to one that resolves to the same
  output keeps the output (no dispose / re-init / placeholder).
* Both builders: switching from an explicit `binder` to `null` now uses the
  provider's binder instead of keeping the old explicit one.
* Both builders: `placeholder` is only built while there is no output.
* Both builders detect an input change with `YxBinder.inputEquality`, so a
  custom `inputEquality` that tells apart `==` values is respected.
* Both builders compare outputs by identity, so a fresh output that is `==`
  to the previous one is picked up.
* `YxAutoBinderBuilder` reads the output by the id its `bind` returned
  instead of re-running the resolver on every output change.
* **Breaking:** requires `yx_binder: ^2.0.0`.
* `YxBinderBuilder` accepts a supertype of entry output types as `Output`
  (see `readOutput` in `yx_binder` 2.0.0).

## 1.0.0

* Initial release
