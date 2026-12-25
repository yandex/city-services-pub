import 'package:flutter/material.dart';
import 'package:yx_binder/yx_binder.dart';
import 'package:yx_binder_flutter/yx_binder_flutter.dart';

/// Demonstrates [YxAutoBinder] + [YxAutoBinderBuilder].
///
/// Problem solved: create an object when a screen appears (push) and
/// dispose it when the screen disappears (pop). The widget never touches
/// the object after it was disposed.
///
/// [YxAutoBinderBuilder] sits at the root of a screen, where the data needed
/// to create the object is available - in this sample, the order.
///
/// Flow:
/// - The user opens an order from the list
/// - The user opens its details or its chat
/// - The screen creates its controller on push and disposes it on pop
/// - Two screens of the same order share one controller
void main() {
  runApp(const AutoBinderBuilderExample());
}

class Order {
  final String id;
  final String title;

  const Order({required this.id, required this.title});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Order && id == other.id && title == other.title;

  @override
  int get hashCode => Object.hash(id, title);
}

// ─────────────────────────────────────────────────────────────
// Controllers: any objects that have to be set up and released
// ─────────────────────────────────────────────────────────────

/// Holds the order status.
class OrderController {
  final String orderId;
  final status = ValueNotifier<String>('new');

  OrderController({required this.orderId});

  // Pretend to load the status; the placeholder is shown meanwhile.
  Future<void> init() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    status.value = 'accepted';
  }

  void moveOn() => status.value = 'on the way';

  Future<void> dispose() async => status.dispose();
}

/// Holds the chat with the client of the order.
class OrderChatController {
  final String orderId;
  final messageCount = ValueNotifier<int>(0);

  OrderChatController({required this.orderId});

  Future<void> init() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }

  void send() => messageCount.value++;

  Future<void> dispose() async => messageCount.dispose();
}

// ─────────────────────────────────────────────────────────────
// Bindings: one controller of each type per order id
// ─────────────────────────────────────────────────────────────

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

/// Same approach as [OrderControllerBinding], with another output type.
class OrderChatControllerBinding
    extends YxResolvingBinding<Order, OrderChatController> {
  @override
  OrderChatController provideOutput(Order input) =>
      OrderChatController(orderId: input.id);

  @override
  Future<void> initOutput({
    required OrderChatController output,
    required Order input,
  }) =>
      output.init();

  @override
  Future<void> disposeOutput({
    required OrderChatController output,
    required Order input,
  }) =>
      output.dispose();

  @override
  YxOutputId? resolve(Order order) => order.id;
}

class AutoBinderBuilderExample extends StatefulWidget {
  const AutoBinderBuilderExample({super.key});

  @override
  State<AutoBinderBuilderExample> createState() =>
      _AutoBinderBuilderExampleState();
}

class _AutoBinderBuilderExampleState extends State<AutoBinderBuilderExample> {
  // Create the binder and register bindings. Output ids do not clash:
  // outputs are isolated by type.
  final _binder = YxAutoBinder.create<Order>(
    entries: [
      OrderControllerBinding(),
      OrderChatControllerBinding(),
    ],
  );

  @override
  void dispose() {
    _binder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      builder:
          // Provide the binder.
          // Here it wraps the whole app for simplicity and access from every
          // screen, but prefer scoping binders to the features that need them.
          (context, child) => YxAutoBinderProvider<Order>(
        binder: _binder,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const OrderListScreen(),
    );
  }
}

/// Screen listing orders.
class OrderListScreen extends StatelessWidget {
  static const _orders = [
    Order(id: '42', title: 'Airport'),
    Order(id: '43', title: 'Office'),
    Order(id: '44', title: 'Home'),
  ];

  const OrderListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Orders')),
      body: ListView.builder(
        itemCount: _orders.length,
        itemBuilder: (context, index) {
          final order = _orders[index];

          return ListTile(
            leading: const Icon(Icons.local_taxi_outlined),
            title: Text('Order ${order.id}: ${order.title}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => OrderScreen(order: order),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Order screen - navigate to details and chat.
class OrderScreen extends StatelessWidget {
  final Order order;

  const OrderScreen({required this.order, super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Order ${order.id}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('Details'),
            trailing: const Icon(Icons.chevron_right),
            onTap:
                // Open details - creates an OrderController.
                () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => OrderDetailsScreen(order: order),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.chat_outlined),
            title: const Text('Chat'),
            trailing: const Icon(Icons.chevron_right),
            onTap:
                // Open chat - creates an OrderChatController.
                () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => OrderChatScreen(order: order),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Order details screen.
///
/// On push → `initState` → `bind<OrderController>` → the controller is
/// created and initialized for [order].
///
/// On pop → `dispose` → `unbind` → the controller is disposed.
class OrderDetailsScreen extends StatelessWidget {
  final Order order;

  const OrderDetailsScreen({required this.order, super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Details: ${order.title}')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: YxAutoBinderBuilder<Order, OrderController>(
          input: order.toInput(),
          // While the controller is missing or still initializing, show
          // the placeholder.
          placeholder: (_) => const Card(
            child: ListTile(title: Text('Loading details...')),
          ),
          // The builder receives a ready-to-use controller.
          builder: (_, controller) => ValueListenableBuilder<String>(
            valueListenable: controller.status,
            builder: (_, status, __) => Card(
              child: ListTile(
                leading: const Icon(Icons.local_taxi),
                title: Text(order.title),
                subtitle: Text('Status: $status'),
                trailing: TextButton(
                  onPressed: controller.moveOn,
                  child: const Text('Move on'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Order chat screen.
///
/// Same composition as details, with [OrderChatController].
class OrderChatScreen extends StatelessWidget {
  final Order order;

  const OrderChatScreen({required this.order, super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Chat: ${order.title}')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: YxAutoBinderBuilder<Order, OrderChatController>(
          input: order.toInput(),
          placeholder: (_) => const Card(
            child: ListTile(title: Text('Loading chat...')),
          ),
          builder: (_, controller) => ValueListenableBuilder<int>(
            valueListenable: controller.messageCount,
            builder: (_, count, __) => Card(
              child: ListTile(
                leading: const Icon(Icons.chat),
                title: Text('$count messages'),
                trailing: TextButton(
                  onPressed: controller.send,
                  child: const Text('Send'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
