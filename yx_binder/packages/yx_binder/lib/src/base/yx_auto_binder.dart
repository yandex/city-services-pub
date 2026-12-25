import 'package:collection/collection.dart';
import 'package:meta/meta.dart';
import 'package:yx_binder/src/base/yx_binder_entry.dart';
import 'package:yx_binder/src/binder/yx_default_auto_binder.dart';

import 'yx_bindable.dart';
import 'yx_binder.dart';

/// Consumer-driven contract for binders with bind/unbind lifecycle.
///
/// Instead of the host explicitly adding/removing inputs, the consumer
/// declares interest in a specific `Output` for a given [Input] via
/// [bind] and releases it via [unbind].
abstract interface class YxAutoBinder<Input>
    implements YxBinder<Input>, YxBindable<Input> {
  @factory
  static YxDefaultAutoBinder<Input> create<Input>({
    required List<YxBinderEntry<Input>> entries,
    Equality<Input> inputEquality = const DefaultEquality(),
  }) =>
      YxDefaultAutoBinder<Input>(
        entries: entries,
        inputEquality: inputEquality,
      );
}
