import 'package:yx_binder/yx_binder.dart';

/// Example: YxManualBinder, controllers that follow a changing set of orders
/// (manual-driven), with two kinds of controller and priority.
///
/// - An incoming offer gets an OfferController.
/// - An accepted order with a tariff gets an AcceptedOrderController.
/// - Only one of them exists for an order at a time: the accepted one wins.
///
/// A hand-written manager compares the old and new order sets in several
/// loops: which orders need an offer controller, which need an accepted one,
/// which controllers must be disposed. Here matching, lifecycle and removal
/// are declared once, and a single `replaceInputs(orders)` call handles
/// everything.
Future<void> main() async {
  final binder = YxManualBinder.create<Order>(
    entries: AcceptedOrderBinding()
        .resolving(
          // An accepted controller exists while this returns an id: created
          // if missing, kept if alive. `null` disposes it if alive. Each
          // order id gets its own controller.
          (order) => order.isAccepted && order.tariff != null ? order.id : null,
        )
        // prioritizedOver() sets priority among entries top-to-bottom: when
        // the accepted entry matches an order, the offer entry yields.
        //
        // Output ids of one output type do not collide with those of another.
        .prioritizedOver(
          // The offer entry matches every order.
          OfferBinding().resolving((order) => order.id),
        ),
  );

  // Every change of the set is printed by the stream subscription.
  final subscription = binder.outputs
      .readAllOutputStream<OfferController>()
      .listen((offers) => print('  (stream) offers: $offers'));

  // --- Wave 1: two incoming offers ---
  await binder.replaceInputs([
    const Order(id: 'A', isAccepted: false).toInput(),
    const Order(id: 'B', isAccepted: false).toInput(),
  ]);
  _printState(binder);

  // --- Wave 2: order A accepted (with a tariff), order C appeared ---
  //
  // The accepted entry matches A → the offer entry yields for A
  //   → OfferController(A) disposed, AcceptedOrderController(A) created.
  // B is unchanged → kept.
  // C is new → OfferController(C) created.
  await binder.replaceInputs([
    const Order(id: 'A', isAccepted: true, tariff: 'economy').toInput(),
    const Order(id: 'B', isAccepted: false).toInput(),
    const Order(id: 'C', isAccepted: false).toInput(),
  ]);
  _printState(binder);

  // --- Wave 3: order B completed (removed) ---
  //
  // B is no longer in the input set → OfferController(B) disposed.
  await binder.replaceInputs([
    const Order(id: 'A', isAccepted: true, tariff: 'economy').toInput(),
    const Order(id: 'C', isAccepted: false).toInput(),
  ]);
  _printState(binder);

  print('--- Reading by order id ---');
  print(
    'offer("A")    : ${binder.outputs.readOutputById<OfferController>('A')}',
  );
  print(
    'accepted("A") : '
    '${binder.outputs.readOutputById<AcceptedOrderController>('A')}',
  );
  print(
    'offer("C")    : ${binder.outputs.readOutputById<OfferController>('C')}',
  );
  // A common supertype reads the one controller of an order, whatever kind.
  print(
    'any("A")      : ${binder.outputs.readOutputById<OrderController>('A')}',
  );

  await subscription.cancel();
  await binder.dispose();
}

// ─────────────────────────────────────────────────────────────
// Domain model
// ─────────────────────────────────────────────────────────────

class Order {
  final String id;
  final bool isAccepted;
  final String? tariff;

  const Order({required this.id, required this.isAccepted, this.tariff});

  // Resolvers read `isAccepted` and `tariff`, so equality includes them: an
  // order whose fields changed is a new input and is resolved again. Equal
  // inputs must resolve to the same id (see "Resolver contract" in the
  // yx_binder guide, docs/guide.md in the repository).
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Order &&
          id == other.id &&
          isAccepted == other.isAccepted &&
          tariff == other.tariff;

  @override
  int get hashCode => Object.hash(id, isAccepted, tariff);

  @override
  String toString() => 'Order($id, accepted: $isAccepted, tariff: $tariff)';
}

// ─────────────────────────────────────────────────────────────
// Controllers: any objects that have to be set up and released
// ─────────────────────────────────────────────────────────────

abstract interface class OrderController {
  String get orderId;
}

class OfferController implements OrderController {
  @override
  final String orderId;

  OfferController({required this.orderId});

  Future<void> init() async => print('[init] OfferController($orderId)');

  Future<void> dispose() async => print('[dispose] OfferController($orderId)');

  @override
  String toString() => 'OfferController($orderId)';
}

class AcceptedOrderController implements OrderController {
  @override
  final String orderId;

  AcceptedOrderController({required this.orderId});

  Future<void> init() async =>
      print('[init] AcceptedOrderController($orderId)');

  Future<void> dispose() async =>
      print('[dispose] AcceptedOrderController($orderId)');

  @override
  String toString() => 'AcceptedOrderController($orderId)';
}

// ─────────────────────────────────────────────────────────────
// Bindings
// ─────────────────────────────────────────────────────────────

class OfferBinding implements YxBinding<Order, OfferController> {
  @override
  OfferController provideOutput(Order input) =>
      OfferController(orderId: input.id);

  @override
  Future<void> initOutput({
    required OfferController output,
    required Order input,
  }) =>
      output.init();

  @override
  Future<void> disposeOutput({
    required OfferController output,
    required Order input,
  }) =>
      output.dispose();
}

/// Same shape as [OfferBinding], with another output type.
class AcceptedOrderBinding
    implements YxBinding<Order, AcceptedOrderController> {
  @override
  AcceptedOrderController provideOutput(Order input) =>
      AcceptedOrderController(orderId: input.id);

  @override
  Future<void> initOutput({
    required AcceptedOrderController output,
    required Order input,
  }) =>
      output.init();

  @override
  Future<void> disposeOutput({
    required AcceptedOrderController output,
    required Order input,
  }) =>
      output.dispose();
}

// ─────────────────────────────────────────────────────────────

void _printState(YxDefaultManualBinder<Order> binder) {
  print('--------------------------------');
  print(
    'Offers  : ${binder.outputs.readAllOutputs<OfferController>().toList()}',
  );
  print(
    'Accepted: '
    '${binder.outputs.readAllOutputs<AcceptedOrderController>().toList()}',
  );
  print('');
}
