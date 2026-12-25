import 'package:yx_binder/yx_binder.dart';

/// Creates an [Output] from an [Input].
typedef YxAnonymousBindingProvider<Input, Output> = Output Function(
  Input input,
);

/// Disposes an [Output] that was created for [Input].
typedef YxAnonymousBindingDisposer<Input, Output> = Future<void> Function(
  Output output,
  Input input,
);

/// Initializes an [Output] after it has been created for [Input].
typedef YxAnonymousBindingInitializer<Input, Output> = Future<void> Function(
  Output output,
  Input input,
);

/// [YxBinding] implementation backed by plain callbacks.
///
/// Prefer this when a full class is unnecessary — pass lambdas via
/// [YxBinding.anonymous].
class YxAnonymousBinding<Input, Output> implements YxBinding<Input, Output> {
  final YxAnonymousBindingProvider<Input, Output> _provideOutput;
  final YxAnonymousBindingInitializer<Input, Output> _initOutput;
  final YxAnonymousBindingDisposer<Input, Output> _disposeOutput;

  const YxAnonymousBinding({
    required YxAnonymousBindingProvider<Input, Output> provideOutput,
    required YxAnonymousBindingInitializer<Input, Output> initOutput,
    required YxAnonymousBindingDisposer<Input, Output> disposeOutput,
  })  : _provideOutput = provideOutput,
        _initOutput = initOutput,
        _disposeOutput = disposeOutput;

  @override
  Future<void> disposeOutput({required Output output, required Input input}) =>
      _disposeOutput(output, input);

  @override
  Future<void> initOutput({required Output output, required Input input}) =>
      _initOutput(output, input);

  @override
  Output provideOutput(Input input) => _provideOutput(input);
}
