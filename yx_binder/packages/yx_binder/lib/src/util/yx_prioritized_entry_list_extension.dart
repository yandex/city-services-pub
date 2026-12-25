import '../base/yx_binder_entry.dart';
import 'yx_binder_entry_extension.dart';
import '../binder/yx_default_manual_binder.dart';
import '../binder/yx_default_auto_binder.dart';
import '../base/yx_binding.dart';

/// First-match-wins grouping for [YxBinderEntry]s.
///
/// For a given input, only the **earliest** entry in the list whose resolver
/// returns a non-null [YxOutputId] produces an output. All lower-priority
/// entries yield automatically.
///
/// **Important:** this combinator is designed for [YxDefaultManualBinder]
/// (manual-driven reconciliation), where the host pushes all inputs and
/// every entry is evaluated together. It does **not** work correctly with
/// [YxDefaultAutoBinder], which isolates each entry — the cross-entry
/// priority checks will suppress a match without creating the
/// higher-priority output.
///
/// ```dart
/// YxManualBinder.create<Order>(
///   entries: [
///     ...[
///       OutputABinding().resolving(
///         (order) => order.isActive ? order.id : null,
///       ),
///       // Fallback — every order that doesn't qualify for OutputA.
///       OutputBBinding().resolving((order) => order.id),
///     ].prioritized(),
///   ],
/// )
/// ```
extension YxPrioritizedEntryListExtension<Input> on List<YxBinderEntry<Input>> {
  /// Returns a new list of entries where each resolver is wrapped with
  /// priority-aware logic that yields to higher-priority siblings.
  ///
  /// Priority is determined by position: index 0 is highest. The list is
  /// copied: changing it afterwards does not change the result.
  List<YxBinderEntry<Input>> prioritized() {
    final source = List.of(this, growable: false);

    return [
      for (int i = 0; i < source.length; i++)
        source[i].withResolver((input) {
          for (int j = 0; j < i; j++) {
            if (source[j].resolver(input) != null) return null;
          }
          return source[i].resolver(input);
        }),
    ];
  }
}

/// Shorthand for creating a prioritized group of two entries.
///
/// ```dart
/// OutputABinding().resolving(...).prioritizedOver(
///   OutputBBinding().resolving((order) => order.id),
/// )
/// ```
extension YxPrioritizedEntryExtension<Input> on YxBinderEntry<Input> {
  /// Returns `[this, fallback].prioritized()`.
  ///
  /// This entry has higher priority — if it matches, [fallback] yields.
  List<YxBinderEntry<Input>> prioritizedOver(YxBinderEntry<Input> fallback) =>
      [this, fallback].prioritized();
}
