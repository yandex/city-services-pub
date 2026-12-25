import 'package:yx_binder/yx_binder.dart';

/// Example: YxAutoBinder, one order controller shared by consumers
/// (consumer-driven).
///
/// Several parts of the app need the controller of the same order, for
/// example a chat with the client and a route tracker. None of them knows the
/// whole set of orders. Each consumer binds when it starts and unbinds when it
/// is done. The controller is created on the first `bind` and disposed only
/// when the last consumer calls `unbind`.
///
/// Scenario:
///   1. The chat opens order 42 → OrderController(42) is created
///   2. The route tracker also opens order 42 → shared, no second controller
///   3. The chat closes → the controller is still alive (the tracker uses it)
///   4. The route tracker closes → the controller is disposed
///   5. The chat opens order 43 → a new OrderController(43)
///   6. The chat closes → OrderController(43) is disposed
Future<void> main() async {
  final binder = YxAutoBinder.create<Order>(
    entries: [OrderControllerBinding()],
  );

  const order42 = Order(id: '42', status: 'accepted');
  const order43 = Order(id: '43', status: 'accepted');

  // 1. The chat opens order 42.
  binder.bind<OrderController>(order42.toInput());
  await binder.whenIdle();
  print('After the chat opened order 42:');
  _printState(binder);

  // 2. The route tracker opens the same order.
  binder.bind<OrderController>(order42.toInput());
  await binder.whenIdle();
  print('After the route tracker opened order 42 (shared):');
  _printState(binder);

  // 3. The chat closes.
  binder.unbind<OrderController>(order42.toInput());
  await binder.whenIdle();
  print('After the chat closed (the tracker still uses it):');
  _printState(binder);

  // 4. The route tracker closes: it was the last consumer.
  binder.unbind<OrderController>(order42.toInput());
  await binder.whenIdle();
  print('After the route tracker closed (last consumer):');
  _printState(binder);

  // 5. The chat opens another order.
  binder.bind<OrderController>(order43.toInput());
  await binder.whenIdle();
  print('After the chat opened order 43:');
  _printState(binder);

  // 6. The chat closes.
  binder.unbind<OrderController>(order43.toInput());
  await binder.whenIdle();
  print('After the chat closed order 43:');
  _printState(binder);

  await binder.dispose();
}

// ─────────────────────────────────────────────────────────────
// Domain model
// ─────────────────────────────────────────────────────────────

class Order {
  final String id;
  final String status;

  const Order({required this.id, required this.status});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Order && id == other.id && status == other.status;

  @override
  int get hashCode => Object.hash(id, status);
}

/// Any object that has to be set up and released: here it only prints.
class OrderController {
  final String orderId;

  OrderController({required this.orderId});

  Future<void> init() async => print('  [init] OrderController($orderId)');

  Future<void> dispose() async =>
      print('  [dispose] OrderController($orderId)');

  @override
  String toString() => 'OrderController($orderId)';
}

// ─────────────────────────────────────────────────────────────
// Binding
// ─────────────────────────────────────────────────────────────

/// One controller per order id.
class OrderControllerBinding
    extends YxResolvingBinding<Order, OrderController> {
  @override
  OrderController provideOutput(Order input) =>
      OrderController(orderId: input.id);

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

// ─────────────────────────────────────────────────────────────

void _printState(YxDefaultAutoBinder<Order> binder) {
  print('  controllers: ${binder.outputs.readAllOutputs<OrderController>()}');
  print('');
}
