import 'package:meta/meta.dart';
import 'package:yx_binder/src/base/yx_binding.dart';

/// Internal address of an output cell inside a binder.
///
/// Combines:
/// - [id] — the raw output id produced by the user-supplied resolver;
/// - [outputType] — the runtime [Type] this entry produces, so two entries
///   returning the same id for different output types do not collide;
/// - [scope] — the optional scope carried by the originating
///   `YxBindingInput`, which lets multiple cells coexist for otherwise
///   equal `(id, outputType)` pairs.
///
/// Two [YxResolverResult]s are equal if and only if all three fields are
/// equal — including both [scope]s being `null` for shared cells.
@internal
class YxResolverResult {
  /// The output id for the input.
  final YxOutputId id;

  /// The runtime [Type] of the output this entry produces.
  final Type outputType;

  /// Optional scope carried over from the originating `YxBindingInput`.
  ///
  /// `null` denotes the shared cell.
  final Object? scope;

  YxResolverResult({
    required this.id,
    required this.outputType,
    this.scope,
  }) : hashCode = Object.hash(id, outputType, scope);

  /// Computed once: a binder looks the same key up in several maps.
  @override
  final int hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is YxResolverResult &&
          id == other.id &&
          outputType == other.outputType &&
          scope == other.scope;
}
