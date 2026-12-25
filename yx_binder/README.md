# yx_binder packages

*Inputs in, outputs out. That simple.*

Lifecycle of a changing set of objects for Dart / Flutter: objects for inputs, created when an
input appears, shared by inputs with the same id, disposed when no input needs them anymore.

## Library Components

The library group currently consists of:

- **[yx_binder](packages/yx_binder)**: The core library, pure Dart
- **[yx_binder_flutter](packages/yx_binder_flutter)**: Flutter widgets for yx_binder

yx_binder is part of the
[yx_architecture](https://github.com/yandex/city-services-pub/tree/main/yx_architecture) family
together with yx_scope, yx_state and yx_navigation, but does not depend on them.

## Documentation

- [Guide](docs/guide.md) - concepts and the full reference.
- [Cookbook](docs/cookbook.md) - short recipes for common tasks.

## Agent skills

Both packages ship an [Agent Skill](https://agentskills.io/specification) for AI coding agents:

| Skill | Ships in | Covers |
|---|---|---|
| `yx-binder-fundamentals` | [yx_binder](packages/yx_binder) | binders, bindings, resolvers, lifecycle and errors |
| `yx-binder-flutter-fundamentals` | [yx_binder_flutter](packages/yx_binder_flutter) | the widgets that tie an output to the widget tree |

Any project that has a package as a direct dependency can install its skill with the
[Dart skills CLI](https://dart.dev/ai/package-skills)
([announcement](https://dart.dev/blog/skills-cli-1-0-bundle-and-distribute-ai-agent-skills-for-your-packages)):

```sh
fvm dart run skills@ get --agent <claude|codex|cursor|copilot|cline|opencode|antigravity|generic>
```

The CLI has to be version 1.0 or newer. Only direct dependencies are scanned: a Flutter app gets
both skills when its `pubspec.yaml` lists both `yx_binder` and `yx_binder_flutter`.
