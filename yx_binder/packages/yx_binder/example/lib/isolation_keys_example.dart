import 'package:yx_binder/yx_binder.dart';

/// Example: YxAutoBinder, a separate controller for the same order
/// (isolation keys).
///
/// Two parts of the app use the same order but must not share its
/// controller: the driver's flow and a support tool. The support tool binds
/// the order with its own isolation key and gets its own controller.
/// Consumers with the same key share one controller. A fresh `Object()` as
/// the key gives a controller nobody else can join while you keep the key to
/// yourself; keep it to unbind later.
///
/// Scenario:
///   1. The driver's flow opens order 42 → OrderController #1
///   2. The support tool opens order 42 with the key 'support'
///      → OrderController #2, not shared with the driver's flow
///   3. Another screen of the driver's flow opens order 42 → shares #1
///   4. Another screen of the support tool opens order 42 with the key
///      'support' → shares #2
///   5. Reading by id with and without the key
///   6. A private key → OrderController #3, nobody else can join it
///   7. Everyone closes → all controllers are disposed
Future<void> main() async {
  final binder = YxAutoBinder.create<Order>(
    entries: [OrderControllerBinding()],
  );

  const order = Order(id: '42');

  // 1. The driver's flow: the shared controller.
  binder.bind<OrderController>(order.toInput());
  await binder.whenIdle();
  print('After the driver opened order 42:');
  _printState(binder);

  // 2. The support tool: its own controller for the same order.
  binder.bind<OrderController>(order.toScopedInput('support'));
  await binder.whenIdle();
  print('After the support tool opened order 42 with its own key:');
  _printState(binder);

  // 3. Another screen of the driver's flow joins the shared controller.
  binder.bind<OrderController>(order.toInput());
  await binder.whenIdle();
  print('After one more driver screen opened order 42 (shared):');
  _printState(binder);

  // 4. Another screen of the support tool: the same key shares #2.
  binder.bind<OrderController>(order.toScopedInput('support'));
  await binder.whenIdle();
  print('After one more support screen opened order 42 (shared by key):');
  _printState(binder);

  // 5. Reading by id: the key selects the controller.
  print('Reading by id:');
  print('  driver : ${binder.outputs.readOutputById<OrderController>('42')}');
  print(
    '  support: '
    '${binder.outputs.readOutputById<OrderController>('42', scope: 'support')}',
  );
  print('');

  // 6. A private key: a controller nobody else can join. Keep the key:
  // `unbind` needs the same object.
  final privateKey = Object();
  binder.bind<OrderController>(order.toScopedInput(privateKey));
  await binder.whenIdle();
  print('After binding with a private key:');
  _printState(binder);

  // 7. Everyone closes.
  binder
    ..unbind<OrderController>(order.toInput())
    ..unbind<OrderController>(order.toInput())
    ..unbind<OrderController>(order.toScopedInput('support'))
    ..unbind<OrderController>(order.toScopedInput('support'))
    ..unbind<OrderController>(order.toScopedInput(privateKey));
  await binder.whenIdle();
  print('After everyone closed:');
  _printState(binder);

  await binder.dispose();
}

// ─────────────────────────────────────────────────────────────
// Domain model
// ─────────────────────────────────────────────────────────────

class Order {
  final String id;

  const Order({required this.id});

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Order && id == other.id;

  @override
  int get hashCode => id.hashCode;
}

/// Any object that has to be set up and released: here it only prints.
/// The number tells controllers of the same order apart.
class OrderController {
  static int _created = 0;

  final String orderId;
  final int number = ++_created;

  OrderController({required this.orderId});

  Future<void> init() async => print('  [init] $this');

  Future<void> dispose() async => print('  [dispose] $this');

  @override
  String toString() => 'OrderController($orderId #$number)';
}

// ─────────────────────────────────────────────────────────────
// Binding
// ─────────────────────────────────────────────────────────────

/// One controller per order id and isolation key.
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
