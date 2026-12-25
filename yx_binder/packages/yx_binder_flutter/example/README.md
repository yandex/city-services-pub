# yx_binder_flutter examples

- [`lib/auto_binder_builder_example.dart`](lib/auto_binder_builder_example.dart) - consumer-driven:
  a screen creates its controller on push and disposes it on pop; two screens of the same order
  share one controller.
- [`lib/binder_builder_example.dart`](lib/binder_builder_example.dart) - manual-driven: the app
  manages the set of orders, widgets receive their controllers reactively.

Platform folders are not included. To run an example, generate them and pass the file as the
target:

```sh
flutter create --empty .
flutter run -t lib/auto_binder_builder_example.dart
```

`flutter create --empty .` also adds a minimal `lib/main.dart`; the examples do not use it.
