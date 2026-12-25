import 'package:test/test.dart';
import 'package:yx_binder/yx_binder.dart';

/// Example: waiting for the binder in tests.
///
/// Creation and disposal are queued: right after `bind` or `unbind` the
/// binder has not run them yet. Wait for the queue with `whenIdle()` instead
/// of `Future.delayed(Duration.zero)`: it waits for every queued operation,
/// however many async steps `init` and `dispose` take.
void main() {
  group('OrderControllerBinding', () {
    const order = Order(id: '42');

    // `whenIdle()` is declared on the default binders, not on the
    // `YxAutoBinder` interface, so the field has the concrete type.
    late YxDefaultAutoBinder<Order> binder;

    setUp(() {
      binder = YxAutoBinder.create<Order>(
        entries: [OrderControllerBinding()],
      );
    });

    tearDown(() => binder.dispose());

    test('creates and initializes a controller once the queue is idle',
        () async {
      binder.bind<OrderController>(order.toInput());

      // Queued, not created yet.
      expect(
        binder.outputs.readOutput<OrderController>(order.toInput()),
        isNull,
      );

      await binder.whenIdle();

      final controller =
          binder.outputs.readOutput<OrderController>(order.toInput());

      expect(controller, isNotNull);
      expect(controller!.isInitialized, isTrue);
    });

    test('disposes the controller when the last consumer unbinds', () async {
      binder
        ..bind<OrderController>(order.toInput())
        ..bind<OrderController>(order.toInput());
      await binder.whenIdle();

      final controller =
          binder.outputs.readOutput<OrderController>(order.toInput())!;

      binder.unbind<OrderController>(order.toInput());
      await binder.whenIdle();

      // One consumer is left.
      expect(controller.isDisposed, isFalse);

      binder.unbind<OrderController>(order.toInput());
      await binder.whenIdle();

      expect(controller.isDisposed, isTrue);
      expect(
        binder.outputs.readOutput<OrderController>(order.toInput()),
        isNull,
      );
    });
  });
}

class Order {
  final String id;

  const Order({required this.id});

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Order && id == other.id;

  @override
  int get hashCode => id.hashCode;
}

/// A controller that records its lifecycle, so the test can check that
/// `init` and `dispose` were actually called. Both take a few async steps,
/// like real ones.
class OrderController {
  bool isInitialized = false;
  bool isDisposed = false;

  Future<void> init() async {
    await Future<void>.delayed(Duration.zero);
    isInitialized = true;
  }

  Future<void> dispose() async {
    await Future<void>.delayed(Duration.zero);
    isDisposed = true;
  }
}

/// One controller per order id.
class OrderControllerBinding
    extends YxResolvingBinding<Order, OrderController> {
  @override
  OrderController provideOutput(Order input) => OrderController();

  @override
  Future<void> initOutput({
    required OrderController output,
    required Order input,
  }) =>
      output.init();

  @override
  Future<void> disposeOutput({
    required OrderController output,
    required Order input,
  }) =>
      output.dispose();

  @override
  YxOutputId? resolve(Order order) => order.id;
}
