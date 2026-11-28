import '../models/store.dart';
import '../models/studio_entry.dart';

/// Categoria dos gastos da loja que são compra de mercadoria (vira estoque, não despesa).
const storeMerchCategory = 'Mercadoria';

bool _inMonth(DateTime d, DateTime m) => d.year == m.year && d.month == m.month;

/// Resultado da loja num mês. Receita conta quando o dinheiro entra (fiado só ao receber).
class StoreMonth {
  final List<StoreSale> paidSales; // recebidas no mês
  final double operatingExpenses; // gastos da loja (sem mercadoria) + parte dos compartilhados
  final double merchPurchases; // compras de mercadoria no mês (saída de caixa)
  final StoreConfig config;

  const StoreMonth({
    required this.paidSales,
    required this.operatingExpenses,
    required this.merchPurchases,
    required this.config,
  });

  double get revenue => paidSales.fold(0.0, (s, e) => s + e.gross);
  double get fees => paidSales.fold(0.0, (s, e) => s + e.fee);
  double get net => revenue - fees;
  double get costOfGoods => paidSales.fold(0.0, (s, e) => s + e.cost);

  /// Lucro das peças: o que entrou − taxas − custo das peças vendidas.
  double get grossProfit => net - costOfGoods;

  /// Lucro de verdade: lucro das peças − gastos da loja.
  double get profit => grossProfit - operatingExpenses;
  double get margin => revenue > 0 ? profit / revenue : 0;

  // Cofrinhos
  double get toRestock => costOfGoods; // volta para comprar peças
  double get toReserve => profit > 0 ? profit * config.reservePercent : 0;
  double get withdrawal => profit > 0 ? profit - toReserve : 0; // pode ir para casa

  int get pieces => paidSales.fold(0, (s, e) => s + e.quantity);
  int get salesCount => paidSales.map((e) => e.groupId).toSet().length;
  double get averageTicket => salesCount == 0 ? 0 : revenue / salesCount;
  double get fromAppointmentRevenue =>
      paidSales.where((e) => e.fromAppointment).fold(0.0, (s, e) => s + e.gross);
}

double _expenseShare(StudioEntry e, StoreConfig c) =>
    e.isStore ? 1 : (e.isShared ? c.sharedPercent : 0);

StoreMonth storeMonth({
  required DateTime month,
  required List<StoreSale> sales,
  required List<StudioEntry> studioExpenses, // loja + compartilhados
  required StoreConfig config,
}) {
  var operating = 0.0;
  var merch = 0.0;
  for (final e in studioExpenses) {
    if (!e.isExpense || !_inMonth(e.date, month)) continue;
    if (e.isStore && e.category == storeMerchCategory) {
      merch += e.amount;
    } else {
      operating += e.amount * _expenseShare(e, config);
    }
  }
  return StoreMonth(
    paidSales: [for (final s in sales) if (s.paidAt != null && _inMonth(s.paidAt!, month)) s],
    operatingExpenses: operating,
    merchPurchases: merch,
    config: config,
  );
}

/// Quanto já foi investido na loja (mercadoria + estrutura + gastos) e quanto já voltou.
class StoreInvestment {
  final double invested;
  final double recovered; // vendas recebidas, já sem a taxa da maquininha
  const StoreInvestment(this.invested, this.recovered);

  double get progress => invested <= 0 ? (recovered > 0 ? 1 : 0) : (recovered / invested);
  double get missing => (invested - recovered).clamp(0, double.infinity).toDouble();
  bool get paidBack => invested > 0 && recovered >= invested;
}

StoreInvestment storeInvestment(List<StoreSale> sales, List<StudioEntry> studioExpenses, StoreConfig c) =>
    StoreInvestment(
      studioExpenses.where((e) => e.isExpense).fold(0.0, (s, e) => s + e.amount * _expenseShare(e, c)),
      sales.where((s) => s.isPaid).fold(0.0, (s, e) => s + e.net),
    );

/// Vendas no fiado ainda não recebidas, agrupadas por venda.
List<List<StoreSale>> openTabs(List<StoreSale> sales) {
  final groups = <String, List<StoreSale>>{};
  for (final s in sales.where((s) => !s.isPaid)) {
    groups.putIfAbsent(s.groupId, () => []).add(s);
  }
  return groups.values.toList()..sort((a, b) => a.first.date.compareTo(b.first.date));
}

double openTabsTotal(List<StoreSale> sales) => sales.where((s) => !s.isPaid).fold(0.0, (s, e) => s + e.gross);

class ProductStat {
  final StoreProduct product;
  final int sold;
  final DateTime? lastSale;
  const ProductStat(this.product, this.sold, this.lastSale);

  /// Dias desde a última venda (ou desde o cadastro, se nunca vendeu).
  int daysIdle(DateTime now) => now.difference(lastSale ?? product.createdAt).inDays;
}

List<ProductStat> productStats(List<StoreProduct> products, List<StoreSale> sales) {
  final sold = <String, int>{};
  final last = <String, DateTime>{};
  for (final s in sales) {
    final id = s.productId;
    if (id == null) continue;
    sold[id] = (sold[id] ?? 0) + s.quantity;
    if (last[id] == null || s.date.isAfter(last[id]!)) last[id] = s.date;
  }
  return [for (final p in products) ProductStat(p, sold[p.id] ?? 0, last[p.id])];
}

/// Peças com estoque e sem venda há [days] dias ou mais.
List<ProductStat> staleProducts(List<ProductStat> stats, DateTime now, {int days = 30}) =>
    stats.where((s) => s.product.stock > 0 && s.daysIdle(now) >= days).toList()
      ..sort((a, b) => b.daysIdle(now).compareTo(a.daysIdle(now)));

List<ProductStat> bestSellers(List<ProductStat> stats, {int top = 3}) =>
    (stats.where((s) => s.sold > 0).toList()..sort((a, b) => b.sold.compareTo(a.sold))).take(top).toList();

double stockValue(List<StoreProduct> products) => products.fold(0.0, (s, p) => s + p.stockValue);

/// Novo custo médio ao repor [qty] peças a [unitCost] com [current] já em estoque.
double averageCost(StoreProduct current, int qty, double unitCost) {
  final have = current.stock < 0 ? 0 : current.stock;
  final total = have + qty;
  if (total <= 0) return unitCost;
  return (current.cost * have + unitCost * qty) / total;
}
