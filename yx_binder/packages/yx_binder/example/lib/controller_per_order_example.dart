import 'package:yx_binder/yx_binder.dart';

/// Example: YxManualBinder, one controller per order of a changing set
/// (manual-driven).
///
/// The app knows the whole set of orders at once. It pushes the set to the
/// binder, and the binder disposes controllers of removed orders and creates
/// controllers for new ones. Single events (an order added or removed) go
/// through `addInput` and `removeInput`.
///
/// Two rules decide what happens to a controller:
/// - the binding resolves an order to its id, so an updated order with the
///   same id keeps its controller;
/// - the binder finds an order by its `inputEquality`, here the default `==`,
///   which compares all fields. `removeInput` must get the order as the binder
///   last got it, including the status; an order with any other status is not
///   found, and its controller stays alive. Updates go through `replaceInputs`.
///
/// Scenario:
///   1. Orders A and B arrive → OrderController(A) and OrderController(B)
///   2. A is accepted, B is gone, C arrives → A is kept (same id),
///      B is disposed, C is created
///   3. Order D arrives as a single event → OrderController(D)
///   4. Order C is removed as a single event → OrderController(C) is disposed
///   5. The binder is disposed → the remaining controllers are disposed
Future<void> main() async {
  final binder = YxManualBinder.create<Order>(
    entries: [OrderControllerBinding()],
  );

  // 1. The whole set: two new orders.
  await binder.replaceInputs([
    const Order(id: 'A', status: 'new').toInput(),
    const Order(id: 'B', status: 'new').toInput(),
  ]);
  print('After orders A and B arrived:');
  _printState(binder);

  // 2. The whole set again. Order A has a new status but the same id, so
  // its controller is kept as is: it is not recreated and not told about the
  // new status.
  await binder.replaceInputs([
    const Order(id: 'A', status: 'accepted').toInput(),
    const Order(id: 'C', status: 'new').toInput(),
  ]);
  print('After A was accepted, B was gone and C arrived:');
  _printState(binder);

  // 3. A single event: one more order.
  await binder.addInput(const Order(id: 'D', status: 'new').toInput());
  print('After order D arrived:');
  _printState(binder);

  // 4. A single event: an order is removed. The removed order must be equal
  // to the one the binder last got, including the status.
  await binder.removeInput(const Order(id: 'C', status: 'new').toInput());
  print('After order C was removed:');
  _printState(binder);

  // 5. The binder is disposed with the rest of the feature.
  print('Disposing the binder:');
  await binder.dispose();
}

// ─────────────────────────────────────────────────────────────
// Domain model
// ─────────────────────────────────────────────────────────────

/// Equality includes the status: an order with a changed status is a new
/// input for the binder (see the rules at the top of the file).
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

/// One controller per order id: an updated order with the same id keeps its
/// controller.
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

void _printState(YxDefaultManualBinder<Order> binder) {
  print('  controllers: ${binder.outputs.readAllOutputs<OrderController>()}');
  print('');
}
