import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element2.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/error/error.dart' hide LintCode;
import 'package:analyzer/error/listener.dart';
import 'package:custom_lint_builder/custom_lint_builder.dart';
import 'package:yx_scope_linter/src/types.dart';

import '../yx_scope_lint_rule.dart';

class AvoidChildScopeInInitializeQueue extends YXScopeLintRule {
  static const _code = LintCode(
    name: 'avoid_async_dep_child_scope',
    problemMessage: 'Child scope should not have the same lifecycle as its '
        'parent, and therefore the child scope should be neither '
        'an asyncDep nor a rawAsyncDep',
    correctionMessage: 'If you need some dependencies with the same lifecycle '
        'but grouped together, use ScopeModule instead',
    errorSeverity: ErrorSeverity.WARNING,
  );

  const AvoidChildScopeInInitializeQueue() : super(code: _code);

  @override
  void run(
    CustomLintResolver resolver,
    ErrorReporter reporter,
    CustomLintContext context,
  ) {
    yxScopeRegistry(context).addScopeDeclarations((module) {
      for (final dep in module.deps.values) {
        final methodInvocation = dep.field.fields.childEntities
            .whereType<VariableDeclaration>()
            .expand((e) => e.childEntities.whereType<MethodInvocation>())
            .first;
        final depClass = (methodInvocation.staticType as InterfaceType)
            .typeArguments
            .map((e) => e.element3)
            .whereType<ClassElement2>()
            .first;
        final isScopeHolder =
            childScopeHolderValueType.isSuperTypeOf(depClass.thisType);
        final isScopeContainer =
            scopeContainerValueType.isAssignableFromType(depClass.thisType);
        final isAsyncLifecycle =
            asyncLifecycleType.isAssignableFromType(depClass.thisType);
        if (dep.isAsync &&
            (isScopeHolder || (isScopeContainer && isAsyncLifecycle))) {
          reporter.atToken(
            dep.nameToken,
            _code,
          );
        }
      }
    });
  }
}
