import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../database/database_helper.dart';
import '../logic/money.dart';
import '../logic/store_finance.dart';
import '../models/payment_card.dart';
import '../models/store.dart';
import '../models/studio_entry.dart';
import '../models/transaction.dart';
import 'finance_provider.dart';
import 'studio_provider.dart';

class StoreState {
  final List<StoreProduct> products;
  final List<StoreSale> sales;
  final StoreConfig config;
  final bool isLoading;

  const StoreState({
    this.products = const [],
    this.sales = const [],
    this.config = const StoreConfig(),
    this.isLoading = false,
  });

  StoreProduct? product(String? id) {
    if (id == null) return null;
    for (final p in products) {
      if (p.id == id) return p;
    }
    return null;
  }
}

/// One piece in a sale being registered.
class SaleLine {
  final StoreProduct? product;
  final String name;
  final int quantity;
  final double unitPrice;
  final double unitCost;
  final double discount;

  const SaleLine({
    this.product,
    required this.name,
    this.quantity = 1,
    required this.unitPrice,
    required this.unitCost,
    this.discount = 0,
  });

  double get gross => (unitPrice * quantity - discount).clamp(0, double.infinity).toDouble();
}

class StoreNotifier extends StateNotifier<StoreState> {
  StoreNotifier(this._ref) : super(const StoreState(isLoading: true)) {
    load();
  }

  final Ref _ref;
  DatabaseHelper get _db => DatabaseHelper.instance;

  Future<void> load() async {
    final products = await _db.getStoreProducts();
    final sales = await _db.getStoreSales();
    final config = await _db.getStoreConfig();
    state = StoreState(products: products, sales: sales, config: config);
  }

  Future<void> saveConfig(StoreConfig c) async {
    await _db.saveStoreConfig(c);
    state = StoreState(products: state.products, sales: state.sales, config: c);
    // Shared-expense split changes the Studio pró-labore too.
    await _ref.read(studioProvider.notifier).load();
  }

  // ── Peças ────────────────────────────────────────────────────────────────
  Future<void> saveProduct(StoreProduct p) async {
    await _db.saveStoreProduct(p);
    await load();
  }

  Future<void> deleteProduct(String id) async {
    await _db.deleteStoreProduct(id);
    await load();
  }

  // ── Vendas ───────────────────────────────────────────────────────────────
  /// Registers a sale (one row per piece, sharing a group id) and takes the pieces out of stock.
  Future<void> registerSale({
    required List<SaleLine> lines,
    required StorePay pay,
    int installments = 1,
    String? clientName,
    bool fromAppointment = false,
    DateTime? date,
  }) async {
    if (lines.isEmpty) return;
    final when = date ?? DateTime.now();
    final groupId = const Uuid().v4();
    final fee = state.config.feeFor(pay, installments);
    for (final l in lines) {
      await _db.saveStoreSale(StoreSale(
        id: const Uuid().v4(),
        groupId: groupId,
        date: when,
        productId: l.product?.id,
        name: l.name,
        quantity: l.quantity,
        unitPrice: l.unitPrice,
        unitCost: l.unitCost,
        discount: l.discount,
        pay: pay,
        installments: pay == StorePay.credito ? installments : 1,
        feePercent: fee,
        clientName: clientName,
        fromAppointment: fromAppointment,
        paidAt: pay == StorePay.fiado ? null : when,
      ));
      final p = l.product == null ? null : state.product(l.product!.id);
      if (p != null) await _db.saveStoreProduct(p.copyWith(stock: p.stock - l.quantity));
    }
    await load();
  }

  /// Fiado recebido: the money counts in the month it came in.
  Future<void> markPaid(String groupId, {DateTime? when}) async {
    final at = when ?? DateTime.now();
    for (final s in state.sales.where((s) => s.groupId == groupId && !s.isPaid)) {
      await _db.saveStoreSale(s.copyWith(paidAt: at));
    }
    await load();
  }

  /// Undoes a whole sale and puts the pieces back in stock.
  Future<void> deleteSale(String groupId) async {
    final rows = state.sales.where((s) => s.groupId == groupId).toList();
    for (final s in rows) {
      final p = state.product(s.productId);
      if (p != null) await _db.saveStoreProduct(p.copyWith(stock: p.stock + s.quantity));
    }
    await _db.deleteStoreSales([for (final s in rows) s.id]);
    await load();
  }

  // ── Compras e gastos ─────────────────────────────────────────────────────
  /// Reposição: adds pieces to stock (average cost) and records the purchase as a Loja
  /// expense in the Studio ("Mercadoria"), on the card bill when paid by card.
  Future<void> restock({
    required StoreProduct product,
    required int quantity,
    required double unitCost,
    double? newPrice,
    PaymentMethod? paymentMethod,
    PaymentCard? card,
    int installments = 1,
    DateTime? date,
  }) async {
    final current = state.product(product.id) ?? product;
    await _db.saveStoreProduct(current.copyWith(
      stock: current.stock + quantity,
      cost: averageCost(current, quantity, unitCost),
      price: newPrice,
    ));
    await addStoreExpense(
      description: 'Mercadoria: ${current.name} ×$quantity',
      amount: unitCost * quantity,
      category: storeMerchCategory,
      paymentMethod: paymentMethod,
      card: card,
      installments: installments,
      date: date,
    );
    await load();
  }

  /// Loja expense (structure, packaging, merchandise...). Same installment and card-bill
  /// behaviour as Studio expenses, tagged as the Loja's.
  Future<void> addStoreExpense({
    required String description,
    required double amount,
    String? category,
    PaymentMethod? paymentMethod,
    PaymentCard? card,
    int installments = 1,
    DateTime? date,
    String business = bizStore,
  }) async {
    final count = installments < 1 ? 1 : installments;
    final groupId = count > 1 ? const Uuid().v4() : null;
    final parts = splitInstallments(amount, count);
    final start = date ?? DateTime.now();
    final studio = _ref.read(studioProvider.notifier);
    for (var i = 0; i < count; i++) {
      final partDate = addMonthsClamped(start, i);
      final desc = count > 1 ? '$description (${i + 1}/$count)' : description;
      final entryId = const Uuid().v4();
      await studio.addEntry(
        id: entryId,
        amount: parts[i],
        type: 'expense',
        description: desc,
        category: category,
        date: partDate,
        paymentMethod: paymentMethod,
        cardId: card?.id,
        installments: count,
        installmentNumber: i + 1,
        installmentGroupId: groupId,
        business: business,
      );
      if (card != null) {
        await _ref.read(financeProvider.notifier).addTransaction(Transaction(
              id: const Uuid().v4(),
              description: '[Loja] $desc',
              amount: parts[i],
              type: TransactionType.expense,
              date: partDate,
              paymentMethod: paymentMethod,
              cardId: card.id,
              installments: count,
              installmentNumber: i + 1,
              installmentGroupId: groupId,
              studioEntryId: entryId,
            ));
      }
    }
  }
}

final storeProvider = StateNotifierProvider<StoreNotifier, StoreState>((ref) => StoreNotifier(ref));

/// Loja result for the current month (used by home/planning: the withdrawal is household income).
final storeMonthProvider = Provider<StoreMonth>((ref) {
  final store = ref.watch(storeProvider);
  final studio = ref.watch(studioProvider);
  return storeMonth(
    month: DateTime.now(),
    sales: store.sales,
    studioExpenses: studio.storeAndSharedExpenses,
    config: store.config,
  );
});

String saleDateLabel(DateTime d) => DateFormat('dd/MM', 'pt_BR').format(d);
