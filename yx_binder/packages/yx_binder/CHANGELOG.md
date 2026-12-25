## 2.0.0

* Added the `yx-binder-fundamentals` agent skill under `skills/`.
* Outputs shared by several inputs (equal id, output type and scope) now live
  until the last owner is unbound / removed, in both binders. Previously the
  first owner's removal disposed the shared output.
* `YxDefaultAutoBinder`: unbinding and re-binding an input (or binding another
  input with the same id) before the release runs keeps the output.
* Lifecycle errors: a synchronous throw from `initOutput` / `disposeOutput`
  is handled like an asynchronous one; a failed `provideOutput` or
  `disposeOutput` no longer leaves other outputs of the same operation
  unpublished, leaked or disposed twice.
* When several lifecycle callbacks of one `YxDefaultManualBinder` operation
  (or of `dispose()` of either binder) fail, the operation still fails with
  the first error; the others are reported to the caller's zone as uncaught
  errors instead of being dropped.
* An output is removed from the binder when its `disposeOutput` starts,
  not after it completes: a consumer that binds again during a slow dispose
  no longer receives the object being torn down.
* `YxDefaultAutoBinder` resolves an input synchronously in `bind` and keeps
  the resulting output id until `unbind`. A `bind` followed by `unbind`
  before the queued creation runs no longer calls provide / init / dispose.
* `YxDefaultManualBinder.addInput` retries a failed `provideOutput` with the
  input being added, not with an earlier (possibly removed) owner.
* `YxDefaultAutoBinder` creates an output only on behalf of the binding
  that is still active: `bind(a); unbind(a); bind(b)` (same id, or `b`
  equal to `a` by `inputEquality`) provides for `b`.
* `dispose()` can be called more than once, also concurrently: every call
  waits for the same disposal. On failure, each caller receives the original
  error and stack trace in its own error zone.
  `YxDefaultAutoBinder.dispose()` skips creations
  that are still queued (no provide / init / dispose for them).
* `replaceInputs` provides a shared output (several inputs, same id) for the
  first of those inputs in the given order (was: an arbitrary one).
* **Breaking:** `YxBinder.inputEquality` exposes how the binder tells inputs
  apart (`inputEquality` for values + scope). Custom `YxBinder`
  implementations must provide it.
* `dispose()` publishes the removal of all outputs (streams emit `null`)
  before disposing them.
* `readRawOutputs` / `readRawOutputStream` key the map with the binder's
  `inputEquality`; inputs that are `==` but distinct for the binder no
  longer overwrite each other.
* **Breaking:** `YxResolvingBinding<Input, Output extends Object>`; a
  nullable `Output` used to fail at runtime.
* `dispose()` no longer hangs while an output stream subscription is paused
  or inside fake-async zones.
* Emitted output snapshots are no longer cleared by `dispose()`.
* **Breaking:** `YxBindingInput.scope` (and the `scope` of `readOutputById` /
  `readOutputStreamById`, `toScopedInput`) is `Object?` instead of `String?`.
  String scopes keep working.
* `YxBindingInput` equality ignores the type argument: `YxBindingInput<int>(1)
  == YxBindingInput<num>(1)`.
* **Breaking:** `YxBindable.bind` returns the `YxOutputId` the input
  resolved to (`null` if none), fixed until `unbind`. Read the bound output
  with `readOutputById(id, scope: input.scope)`; it does not re-run the
  resolver. Custom `YxBindable` implementations must return it.
* **Breaking:** `.gated()` is removed. A resolver must be stable
  for the binder's lifetime (see `YxBindingResolver`); to turn an output on
  and off with a flag, bind / add the input only while the flag is on.
* `readOutput` / `readOutputStream` and `readOutputById` /
  `readOutputStreamById` accept a supertype of entry output types: it reads
  the single output that is of that type (debug builds fail an assert when
  several match). An entry's own output type still reads only that entry.
  Previously a supertype always read `null`.
* `readRawOutputs` / `readRawOutputStream` fail an assert in debug builds
  when a supertype matches outputs of several types for one input (the map
  keeps only one of them).
* `readOutputStream` / `readOutputStreamById` compare outputs by identity:
  a new output that is `==` to the previous one is emitted.
* `YxDefaultAutoBinder.whenIdle()` / `YxDefaultManualBinder.whenIdle()`:
  completes when every operation requested before the call has finished.

## 1.0.0

* Initial release
