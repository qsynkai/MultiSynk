import 'package:flutter_test/flutter_test.dart';
import 'package:multisynk/logic/store_finance.dart';
import 'package:multisynk/logic/store_pricing.dart';
import 'package:multisynk/models/store.dart';
import 'package:multisynk/models/studio_entry.dart';

import '../support/test_db.dart';

StoreSale sale(String id, double price, double cost,
        {int qty = 1, double discount = 0, double fee = 0, DateTime? date, DateTime? paidAt, bool paid = true, String? group, String? product, bool appt = false}) =>
    StoreSale(
      id: id,
      groupId: group ?? id,
      date: date ?? DateTime(2026, 11, 10),
      productId: product,
      name: 'Peça $id',
      quantity: qty,
      unitPrice: price,
      unitCost: cost,
      discount: discount,
      feePercent: fee,
      fromAppointment: appt,
      paidAt: paid ? (paidAt ?? date ?? DateTime(2026, 11, 10)) : null,
    );

StudioEntry expense(String id, double amount, {String? business, String? category, DateTime? date}) => StudioEntry(
      id: id,
      amount: amount,
      type: 'expense',
      description: id,
      category: category,
      date: date ?? DateTime(2026, 11, 5),
      business: business,
    );

void main() {
  const config = StoreConfig(markup: 2.2, minMargin: 0.30, feeDebit: 0.02, feeCredit: 0.05, feeCreditInstallments: 0.09, reservePercent: 0.10, sharedPercent: 0.20);

  group('calculadora', () {
    test('arredonda para ,90', () {
      expect(roundUpTo90(65.10), closeTo(65.90, 1e-9));
      expect(roundUpTo90(66.00), closeTo(66.90, 1e-9));
      expect(roundUpTo90(65.90), closeTo(65.90, 1e-9));
      expect(roundUpTo90(65.95), closeTo(66.90, 1e-9));
    });

    test('custo R\$ 30 → sugerido R\$ 66,90 com markup 2,2', () {
      final q = quote(30, config);
      expect(q.suggested, closeTo(66.90, 1e-9));
      expect(q.pix.profit, closeTo(36.90, 1e-9));
      expect(q.credit.feeValue, closeTo(3.345, 1e-9));
      expect(q.credit.profit, closeTo(66.90 - 3.345 - 30, 1e-9));
      // preço mínimo mantendo 30% no crédito: 30 / (1 − 0,05 − 0,30)
      expect(q.minPrice, closeTo(30 / 0.65, 1e-9));
      expect(q.maxDiscount, closeTo(1 - (30 / 0.65) / 66.90, 1e-9));
      expect(q.breakEven, closeTo(30 / 0.91, 1e-9));
      expect(q.installment(3), closeTo(22.30, 1e-9));
    });

    test('tabela de descontos marca os que passam da margem mínima', () {
      final rows = quote(30, config).discounts(const [0.05, 0.30, 0.40]);
      expect(rows[0].belowMinMargin, isFalse); // 5%
      expect(rows[1].belowMinMargin, isFalse); // 30% → margem 30,9%
      expect(rows[2].belowMinMargin, isTrue); // 40% → margem ~20%
      expect(rows[2].outcome.price, closeTo(66.90 * 0.6, 1e-9));
    });

    test('sem arredondar e com markup próprio', () {
      expect(suggestedPrice(30, config.copyWith(roundTo90: false), markup: 2.5), 75);
    });
  });

  group('resultado do mês', () {
    test('lucro = vendas − taxas − custo das peças − gastos; mercadoria não é gasto', () {
      final m = storeMonth(
        month: DateTime(2026, 11),
        sales: [
          sale('a', 100, 40, qty: 2, fee: 0.05, appt: true), // bruto 200, taxa 10, custo 80
          sale('b', 60, 25, discount: 10), // bruto 50, custo 25
          sale('c', 90, 30, paid: false), // fiado: não conta
          sale('d', 80, 30, date: DateTime(2026, 10, 30), paidAt: DateTime(2026, 11, 2)), // fiado recebido em nov
          sale('e', 70, 20, date: DateTime(2026, 10, 15)), // outubro
        ],
        studioExpenses: [
          expense('sacolas', 20, business: bizStore, category: 'Embalagem'),
          expense('mercadoria', 500, business: bizStore, category: storeMerchCategory),
          expense('aluguel', 1000, business: bizShared),
          expense('aluguel-out', 1000, business: bizShared, date: DateTime(2026, 10, 5)),
        ],
        config: config,
      );
      expect(m.revenue, 330); // 200 + 50 + 80
      expect(m.fees, closeTo(10, 1e-9));
      expect(m.costOfGoods, 135); // 80 + 25 + 30
      expect(m.grossProfit, closeTo(185, 1e-9));
      expect(m.operatingExpenses, closeTo(220, 1e-9)); // 20 + 20% de 1000
      expect(m.merchPurchases, 500);
      expect(m.profit, closeTo(-35, 1e-9));
      expect(m.toReserve, 0);
      expect(m.withdrawal, 0, reason: 'prejuízo não vira retirada');
      expect(m.toRestock, 135);
      expect(m.pieces, 4);
      expect(m.salesCount, 3);
      expect(m.fromAppointmentRevenue, 200);
    });

    test('lucro positivo se divide em reserva e retirada', () {
      final m = storeMonth(month: DateTime(2026, 11), sales: [sale('a', 300, 100)], studioExpenses: const [], config: config);
      expect(m.profit, 200);
      expect(m.toReserve, closeTo(20, 1e-9));
      expect(m.withdrawal, closeTo(180, 1e-9));
    });
  });

  test('investimento recuperado, fiado e estoque', () {
    final sales = [sale('a', 100, 40, fee: 0.05, product: 'p1'), sale('b', 50, 20, paid: false, group: 'g', product: 'p1')];
    final inv = storeInvestment(sales, [expense('expositor', 400, business: bizStore), expense('aluguel', 1000, business: bizShared)], config);
    expect(inv.invested, closeTo(600, 1e-9));
    expect(inv.recovered, closeTo(95, 1e-9));
    expect(inv.paidBack, isFalse);
    expect(inv.missing, closeTo(505, 1e-9));
    expect(openTabsTotal(sales), 50);
    expect(openTabs(sales).single.single.id, 'b');

    final p1 = StoreProduct(id: 'p1', name: 'Vestido', cost: 40, price: 89.9, stock: 3, createdAt: DateTime(2026, 9, 1));
    final p2 = StoreProduct(id: 'p2', name: 'Brinco', kind: 'Bijuteria', cost: 8, price: 24.9, stock: 10, createdAt: DateTime(2026, 9, 1));
    final stats = productStats([p1, p2], sales);
    expect(stats.first.sold, 2);
    expect(bestSellers(stats).single.product.id, 'p1');
    expect(staleProducts(stats, DateTime(2026, 11, 20)).single.product.id, 'p2');
    expect(stockValue([p1, p2]), 200);
    expect(averageCost(p1, 2, 50), closeTo(44, 1e-9));
  });

  test('peças, vendas e config persistem no banco', () async {
    final h = newTestDb('store', TestClock());
    final p = StoreProduct(id: 'p', name: 'Saia', size: 'M', cost: 35, price: 79.9, stock: 4, createdAt: DateTime(2026, 11, 1));
    await h.saveStoreProduct(p);
    await h.saveStoreSale(sale('s1', 79.9, 35, product: 'p', fee: 0.05));
    await h.saveStoreSale(sale('s2', 79.9, 35, product: 'p', paid: false, group: 'g2'));
    await h.saveStoreConfig(config);

    expect((await h.getStoreProducts()).single.toMap(), p.toMap());
    final sales = await h.getStoreSales();
    expect(sales.length, 2);
    expect(sales.firstWhere((s) => s.id == 's2').isPaid, isFalse);
    expect((await h.getStoreConfig()).toMap(), config.toMap());

    await h.deleteStoreSales(['s1', 's2']);
    expect(await h.getStoreSales(), isEmpty);
    await h.close();
  });

  test('roundtrip de modelos (inclusive JSON da nuvem com inteiros e bool)', () {
    final s = sale('x', 100, 40, qty: 2, discount: 5, fee: 0.05, appt: true);
    expect(StoreSale.fromMap(s.toMap()).toMap(), s.toMap());
    final cloud = {...s.toMap(), 'unit_price': 100, 'from_appointment': true};
    expect(StoreSale.fromMap(cloud).toMap(), s.toMap());
    expect(StoreConfig.fromMap(const {}).toMap(), const StoreConfig().toMap());
    final e = expense('e', 10, business: bizShared);
    expect(StudioEntry.fromMap(e.toMap()).business, bizShared);
  });
}
