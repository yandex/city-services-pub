import 'package:meta/meta.dart';
import 'package:yx_binder/src/base/yx_binder_entry.dart';
import 'package:yx_binder/src/binder/yx_binder_entry_impl.dart';
import 'package:yx_binder/src/binder/yx_resolver_result.dart';
import 'package:yx_binder/src/binding/yx_binding_input.dart';

/// Extensions on [YxBinderEntry] for composing resolvers.
extension YxBinderEntryExtension<Input> on YxBinderEntry<Input> {
  /// Resolves [input] into a [YxResolverResult] addressing one output cell.
  ///
  /// Runs the user-supplied resolver against `input.value`, scopes the id
  /// by [YxBinderEntry.outputType] to prevent cross-type id collisions,
  /// and propagates `input.scope` so isolated and shared cells stay
  /// addressed independently.
  ///
  /// Returns `null` when the resolver does not resolve.
  @internal
  YxResolverResult? resolveInput(YxBindingInput<Input> input) {
    final id = resolver(input.value);

    if (id == null) {
      return null;
    }

    return YxResolverResult(
      id: id,
      outputType: outputType,
      scope: input.scope,
    );
  }

  /// Creates a new entry with a different [resolver] but the same
  /// [binding] and [outputType].
  YxBinderEntry<Input> withResolver(YxBindingResolver<Input> newResolver) =>
      YxBinderEntryImpl<Input>(
        resolver: newResolver,
        binding: binding,
        outputType: outputType,
      );
}
