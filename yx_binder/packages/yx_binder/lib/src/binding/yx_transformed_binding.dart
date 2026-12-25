import 'package:yx_binder/yx_binder.dart';

/// Adapter that wraps a [YxBinding<Transformed, Output>] so it can be used
/// where a [YxBinding<Input, Output>] is expected, by transforming
/// [Input] → [Transformed] before delegating every lifecycle call.
class _YxTransformedBinding<Input, Output, Transformed>
    implements YxBinding<Input, Output> {
  final YxBinding<Transformed, Output> _binding;
  final Transformed Function(Input input) _transform;

  const _YxTransformedBinding({
    required YxBinding<Transformed, Output> binding,
    required Transformed Function(Input input) transform,
  })  : _binding = binding,
        _transform = transform;

  @override
  Output provideOutput(Input input) =>
      _binding.provideOutput(_transform(input));

  @override
  Future<void> disposeOutput({required Output output, required Input input}) =>
      _binding.disposeOutput(output: output, input: _transform(input));

  @override
  Future<void> initOutput({required Output output, required Input input}) =>
      _binding.initOutput(output: output, input: _transform(input));
}

/// Convenience extension on any [YxBinding] to create a
/// [_YxTransformedBinding] in a fluent style.
///
/// ```dart
/// SomeBinding()              // YxBinding<int, bool>
///   .transform<String>(int.parse) // String → int
///   // → YxBinding<String, bool>
/// ```
extension YxTransformedBindingExtension<Payload, Output>
    on YxBinding<Payload, Output> {
  YxBinding<Input, Output> transform<Input>(
    Payload Function(Input input) transformer,
  ) =>
      _YxTransformedBinding<Input, Output, Payload>(
        binding: this,
        transform: transformer,
      );
}
