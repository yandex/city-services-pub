import '../binding/yx_anonymous_binding.dart';
import 'yx_binder_entry.dart';

/// Opaque identifier for a resolved output instance.
///
/// Two inputs that should share the same `Output` must return equal
/// [YxOutputId] values from their match rule.
///
/// An id is part of a hash-map key, and so is the scope of a
/// `YxBindingInput`: the `==` and `hashCode` of both must not change while
/// a binder uses them.
typedef YxOutputId = Object;

/// Maps an [Input] to an [Output] with a managed lifecycle.
///
/// A binding owns the lifecycle of its outputs: it creates
/// ([provideOutput]), initializes ([initOutput]) and eventually
/// disposes ([disposeOutput]) them.
///
/// Matching logic (deciding which inputs are relevant) lives separately
/// in [YxBindingResolver] and is paired with this binding via [YxBinderEntry].
///
/// - [Input] – the value that triggers output creation (e.g. an entity id, a
///   configuration object, etc.).
///
/// - [Output] – the object produced and owned by this binding.
abstract interface class YxBinding<Input, Output> {
  /// Convenience constructor that delegates all three methods to callbacks.
  const factory YxBinding.anonymous({
    required YxAnonymousBindingProvider<Input, Output> provideOutput,
    required YxAnonymousBindingInitializer<Input, Output> initOutput,
    required YxAnonymousBindingDisposer<Input, Output> disposeOutput,
  }) = YxAnonymousBinding<Input, Output>;

  /// Provides the output instance for a matching [input].
  ///
  /// Called when an output for a [YxOutputId] (and scope) is needed and
  /// does not exist yet. If it throws, no output is published for that id;
  /// it is called again when a new owner of the id appears: `addInput` of an
  /// input the binder does not hold, `bind` of an input with no consumers of
  /// this output type, or the next `replaceInputs`. Binding an input that
  /// already has a consumer of this output type does not retry.
  ///
  /// [input] is the creation input: the one that caused the output to be
  /// created. Inputs that later resolve to the same id share the output and
  /// are not passed to it.
  Output provideOutput(Input input);

  /// Initializes the [output] after it has been provided.
  ///
  /// [input] is the creation input, as in [provideOutput].
  ///
  /// If this method throws, the output is **still published** to the binder
  /// (because [provideOutput] already succeeded). The exception propagates to the caller.
  ///
  /// Consumers reading outputs may therefore observe a partially initialized
  /// object. If this is unacceptable, the implementation should guarantee
  /// that [provideOutput] returns a structurally valid instance regardless
  /// of initialization success, or handle rollback internally.
  Future<void> initOutput({
    required Output output,
    required Input input,
  });

  /// Tears down the [output] when it is no longer needed.
  ///
  /// Called when no active input maps to this output's [YxOutputId].
  ///
  /// [input] is the creation input, as in [provideOutput]; when several
  /// inputs shared the output, it may already have been removed.
  ///
  /// The output is removed from the binder **before** this method is
  /// called: reads no longer return it. The binder still waits for this
  /// method before its next operation. If it throws, the error goes to the
  /// caller of the operation, or to the caller's zone when the operation
  /// returns no future (`unbind`).
  ///
  /// Implementations should be defensive — if partial cleanup is possible,
  /// handle it internally rather than relying on the binder to retry.
  Future<void> disposeOutput({
    required Output output,
    required Input input,
  });
}
