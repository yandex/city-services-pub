/// Wraps an input [value] with an optional [scope].
///
/// The binder uses [YxBindingInput] to distinguish shared inputs from
/// isolated ones without leaking the decision into generic types.
///
/// - **Shared** ([YxBindingInput.new]): consumers that pass equal [value]s
///   share the same output instance (default reference-counted behavior).
///
/// - **Scoped** ([YxBindingInput.scoped]): consumers that pass equal
///   [value]s **and** an equal [scope] share an output instance.
///   Different [scope]s yield independent outputs for otherwise equal
///   values. The [scope] is compared with `==`: a name such as a `String`
///   lets any two consumers that agree on it share, while a fresh `Object()`
///   produces a scope that nobody else can reproduce.
///
/// Equality combines [value] equality with [scope] equality and ignores the
/// static type argument `T`, so `YxBindingInput<int>(1)` equals
/// `YxBindingInput<num>(1)`. When a binder is created with a custom
/// `inputEquality` over the domain value type, it is composed with [scope]
/// equality internally, so the public contract stays in terms of the raw
/// value type.
final class YxBindingInput<T> {
  /// The value this input represents.
  final T value;

  /// Optional scope.
  ///
  /// - `null` for shared inputs — equivalence falls back to [value] only.
  /// - non-`null` for isolated inputs — equivalence additionally requires
  ///   the [scope]s to be equal.
  final Object? scope;

  /// Creates a shared input wrapping [value].
  ///
  /// Two shared inputs are equal if and only if their [value]s are equal.
  const YxBindingInput(this.value) : scope = null;

  /// Creates an input scoped by an explicit [scope].
  ///
  /// Two scoped inputs are equal if their [value]s are equal and their
  /// [scope]s are equal.
  const YxBindingInput.scoped(
    this.value, {
    required Object this.scope,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }

    return other is YxBindingInput &&
        other.value == value &&
        other.scope == scope;
  }

  @override
  int get hashCode => Object.hash(value, scope);

  @override
  String toString() => scope == null
      ? 'YxBindingInput($value)'
      : 'YxBindingInput.scoped($value, scope: $scope)';
}
