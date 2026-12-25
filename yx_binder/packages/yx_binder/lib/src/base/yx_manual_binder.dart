import 'package:collection/collection.dart';
import 'package:meta/meta.dart';
import 'package:yx_binder/src/base/yx_binder_entry.dart';
import 'package:yx_binder/src/binder/yx_default_manual_binder.dart';

import 'yx_binder.dart';
import 'yx_binding_input_writer.dart';

/// Manual-driven contract for binders with manual input management.
abstract interface class YxManualBinder<Input>
    implements YxBinder<Input>, YxBindingInputWriter<Input> {
  @factory
  static YxDefaultManualBinder<Input> create<Input>({
    required List<YxBinderEntry<Input>> entries,
    Equality<Input> inputEquality = const DefaultEquality(),
  }) =>
      YxDefaultManualBinder<Input>(
        entries: entries,
        inputEquality: inputEquality,
      );
}
