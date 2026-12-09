import 'package:flutter/widgets.dart';

import 'compatibility_demo/main.dart' as compat;
import 'navigation_config_provider/main.dart' as provider;
import 'quick_start/01 - profile - flutter-first-scenario/main.dart'
    as profile_ui;
import 'quick_start/02 - profile - business-logic-first-scenario/main.dart'
    as profile_logic;
import 'quick_start/03 - schema declaration usage scenario/main.dart' as schema;
import 'quick_start/04 - schema declaration and business logic first scenario/main.dart'
    as driver;
import 'quick_start/04 - schema declaration and business logic first scenario/profile_feature/main.dart'
    as standalone;
import 'quick_start/05 - deeplink handling scenario/main.dart'
    as deep_link_demo;
import 'quick_start/07 - composite deeplink handlers/main.dart' as composite;
import 'route_declarations/01_basic_widget_declaration.dart' as basic;
import 'route_declarations/02_stack_navigation_outlet.dart' as stack;
import 'route_declarations/03_tabs_indexed_declaration.dart' as indexed;
import 'route_declarations/04_tabs_builder_declaration.dart' as tabs;
import 'route_declarations/05_nested_schema_profile.dart' as nested;
import 'route_declarations/06_driver_app_with_tabs_and_profile.dart'
    as driver_tabs;
import 'route_declarations/07_page_factory_combinations.dart' as pages;
import 'route_declarations/08_complex_driver_app.dart' as complex;
import 'strict_hierarchy/main.dart' as hierarchy;

const exampleSections = <String, List<Example>>{
  'Quick start': [
    Example('flutterFirst', 'Flutter-first profile', profile_ui.ProfileApp.new),
    Example(
      'businessLogicFirst',
      'Business-logic-first profile',
      profile_logic.buildExample,
    ),
    Example('schemaDeclaration', 'Schema declaration', schema.DriverApp.new),
    Example(
      'businessLogicSchema',
      'Schema with business logic',
      driver.buildExample,
    ),
    Example(
      'standaloneProfile',
      'Standalone profile feature',
      standalone.buildExample,
    ),
    Example(
      'deeplinks',
      'Deep link handling',
      deep_link_demo.DeeplinkDemoApp.new,
      hasPathDeepLinks: true,
    ),
    Example(
      'compositeDeeplinks',
      'Composite deep link handlers',
      composite.CompositeDeeplinkDemo.new,
      hasPathDeepLinks: true,
    ),
  ],
  'Route declarations': [
    Example(
      'basicWidget',
      'Basic widget declaration',
      basic.BasicWidgetDeclarationApp.new,
    ),
    Example(
      'stackOutlet',
      'Stack navigation outlet',
      stack.StackNavigationApp.new,
    ),
    Example(
      'indexedTabs',
      'Indexed tabs',
      indexed.TabsIndexedDeclarationApp.new,
    ),
    Example(
      'tabsBuilder',
      'Tabs with a builder',
      tabs.TabsBuilderDeclarationApp.new,
    ),
    Example(
      'nestedSchema',
      'Nested profile schema',
      nested.NestedSchemaApp.new,
    ),
    Example(
      'driverTabs',
      'Driver app with tabs and profile',
      driver_tabs.DriverAppWithTabsApp.new,
    ),
    Example(
      'pageFactories',
      'Page factory combinations',
      pages.PageFactoryApp.new,
    ),
    Example(
      'complexDriver',
      'Complex driver app',
      complex.ComplexDriverApp.new,
    ),
  ],
  'Integration': [
    Example(
      'compatibility',
      'Legacy navigation compatibility',
      compat.CompatibilityDemoApp.new,
    ),
    Example(
      'configProvider',
      'Navigation configuration provider',
      provider.NavigationConfigProviderDemoApp.new,
    ),
    Example(
      'strictHierarchy',
      'Strict hierarchy',
      hierarchy.StrictHierarchyExampleApp.new,
    ),
  ],
};

class Example {
  const Example(this.name, this.title, this.buildApp,
      {this.hasPathDeepLinks = false});

  final String name;
  final String title;
  final Widget Function() buildApp;
  final bool hasPathDeepLinks;

  static Example? byName(String? name) => exampleSections.values
      .expand((section) => section)
      .where((example) => example.name == name)
      .firstOrNull;
}
