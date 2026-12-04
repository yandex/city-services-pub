import 'package:analyzer/dart/element/element2.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:custom_lint_builder/custom_lint_builder.dart';

const baseScopeContainerType = TypeChecker.fromName(
  'BaseScopeContainer',
  packageName: 'yx_scope',
);

const depValueType = TypeChecker.fromName(
  'Dep',
  packageName: 'yx_scope',
);
const asyncDepValueType = TypeChecker.fromName(
  'AsyncDep',
  packageName: 'yx_scope',
);

const asyncLifecycleType = TypeChecker.fromName(
  'AsyncLifecycle',
  packageName: 'yx_scope',
);

const childScopeHolderValueType = TypeChecker.fromName(
  'ChildScopeHolder',
  packageName: 'yx_scope',
);

const scopeContainerValueType = TypeChecker.fromName(
  'ScopeContainer',
  packageName: 'yx_scope',
);

const anyDepValueTypes = TypeChecker.any([
  depValueType,
  asyncDepValueType,
]);

const scopeModuleType = TypeChecker.fromName(
  'ScopeModule',
  packageName: 'yx_scope',
);

extension ClassTypeChecker on TypeChecker {
  // custom_lint 0.7 follows supertypes only for classes. Version 0.8 also
  // follows them for enums, mixins and extension types.
  bool isAssignableFromClassType(DartType type) {
    final element = type.element3;
    return isExactlyType(type) ||
        (element is ClassElement2 && element.allSupertypes.any(isExactlyType));
  }
}
