import 'package:yx_binder/src/base/yx_binder_entry.dart';
import 'package:yx_binder/src/binder/yx_binder_entry_impl.dart';
import 'package:yx_binder/src/base/yx_binding.dart';

/// Fluent extensions for creating [YxBinderEntry] from a [YxBinding].
extension YxBindingExtension<Input, Output extends Object>
    on YxBinding<Input, Output> {
  /// Creates an entry from a single [resolver].
  ///
  /// The resolver returns the [YxOutputId] of the output an input needs, or
  /// `null` if the input needs no output of this binding. Inputs that resolve
  /// to the same id and have equal scopes share one output.
  YxBinderEntry<Input> resolving(YxBindingResolver<Input> resolver) =>
      YxBinderEntryImpl<Input>(
        resolver: resolver,
        binding: this,
        outputType: Output,
      );

  /// Creates an entry that tries each resolver in order and returns the first
  /// non-null result.
  ///
  /// Useful when the same binding can be reached through different input
  /// patterns:
  ///
  /// ```dart
  /// SomeBinding().resolvingAny([
  ///   (input) => input.isTypeA ? input.id : null,
  ///   (input) => input.isTypeB ? input.id : null,
  /// ])
  /// ```
  ///
  /// The list is copied: changing it afterwards does not change the entry.
  YxBinderEntry<Input> resolvingAny(List<YxBindingResolver<Input>> resolvers) {
    final copy = List.of(resolvers, growable: false);

    return resolving((input) {
      for (final resolver in copy) {
        final id = resolver(input);
        if (id != null) return id;
      }
      return null;
    });
  }
}
