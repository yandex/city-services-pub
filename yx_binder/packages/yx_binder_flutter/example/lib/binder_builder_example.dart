import 'package:flutter/material.dart';
import 'package:yx_binder/yx_binder.dart';
import 'package:yx_binder_flutter/yx_binder_flutter.dart';

/// Shows how to connect widgets to [YxBinder] and receive [OrderController]
/// instances reactively from a changing list of orders.
///
/// The widget never touches a controller after it was disposed.
void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(home: BinderBuilderExample());
  }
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

/// Any object that has to be set up and released. Here it holds the number
/// of unread messages in a [ValueNotifier].
class OrderController {
  final String orderId;
  final unread = ValueNotifier<int>(0);

  OrderController({required this.orderId});

  // Pretend to load the data; the placeholder is shown meanwhile.
  Future<void> init() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    unread.value = 3;
  }

  void read() => unread.value = 0;

  Future<void> dispose() async => unread.dispose();
}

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

/// Sample: [YxBinder] + [YxBinderBuilder].
///
/// The host owns the set of orders via [YxManualBinder.replaceInputs].
///
/// The binder creates/disposes an [OrderController] per order.
///
/// [YxBinderBuilder] listens to a specific [OrderController] and rebuilds on
/// changes.
class BinderBuilderExample extends StatefulWidget {
  const BinderBuilderExample({super.key});

  @override
  State<BinderBuilderExample> createState() => _BinderBuilderExampleState();
}

class _BinderBuilderExampleState extends State<BinderBuilderExample> {
  // Create the binder. While an order is in the input set, its
  // controller exists.
  final _binder = YxManualBinder.create<Order>(
    entries: [OrderControllerBinding()],
  );

  final _orders = <Order>[const Order(id: '42'), const Order(id: '43')];
  var _nextId = 44;

  @override
  void initState() {
    super.initState();
    // Seed the list of orders.
    _binder.replaceInputs(_orders.map((order) => order.toInput()));
  }

  @override
  void dispose() {
    _binder.dispose();
    super.dispose();
  }

  // Mutate the input set.
  void _addOrder() {
    setState(() {
      _orders.add(Order(id: '${_nextId++}'));
      _binder.replaceInputs(_orders.map((order) => order.toInput()));
    });
  }

  // Mutate the input set.
  void _removeLastOrder() {
    if (_orders.isEmpty) return;

    setState(() {
      _orders.removeLast();
      _binder.replaceInputs(_orders.map((order) => order.toInput()));
    });
  }

  @override
  Widget build(BuildContext context) {
    // Provide [YxBinder] with [Order] as input.
    return YxBinderProvider<Order>(
      binder: _binder,
      child: Scaffold(
        appBar: AppBar(title: const Text('YxBinder + YxBinderBuilder')),
        body: ListView.builder(
          itemCount: _orders.length,
          itemBuilder: (context, index) {
            final order = _orders[index];

            // Subscribe to the [OrderController] for this order.
            return YxBinderBuilder<Order, OrderController>(
              input: order.toInput(),
              // While the output is missing or still initializing, show
              // the placeholder.
              placeholder: (_) =>
                  const ListTile(title: Text('Loading order...')),
              // The builder receives the initialized controller.
              builder: (_, controller) => ValueListenableBuilder<int>(
                valueListenable: controller.unread,
                builder: (_, unread, __) => ListTile(
                  leading: CircleAvatar(child: Text(order.id)),
                  title: Text('Order ${order.id}'),
                  subtitle: Text('Unread messages: $unread'),
                  onTap: controller.read,
                ),
              ),
            );
          },
        ),
        floatingActionButton: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FloatingActionButton(
              onPressed: _addOrder,
              child: const Icon(Icons.add),
            ),
            const SizedBox(height: 8),
            FloatingActionButton(
              onPressed: _removeLastOrder,
              child: const Icon(Icons.remove),
            ),
          ],
        ),
      ),
    );
  }
}
