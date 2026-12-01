import 'package:flutter_test/flutter_test.dart';
import 'package:multisynk/logic/budget.dart';
import 'package:multisynk/models/fixed_expense.dart';
import 'package:multisynk/models/transaction.dart';

import '../support/test_db.dart';

Transaction tx(String id, double amount, DateTime date, {TransactionType type = TransactionType.expense}) =>
    Transaction(id: id, description: id, amount: amount, type: type, date: date);

void main() {
  test('progressão: soma o que realmente sobrou em cada mês fechado do ano', () {
    final now = DateTime(2026, 11, 27);
    const fixed = [FixedExpense(id: 'rent', description: 'Aluguel', amount: 1000, scope: 'personal')];
    final months = closedMonthSavings(
      now: now,
      transactions: [
        tx('sal-set', 3000, DateTime(2026, 9, 5), type: TransactionType.income),
        tx('gasto-set', 1200, DateTime(2026, 9, 10)),
        tx('sal-out', 2000, DateTime(2026, 10, 5), type: TransactionType.income),
        tx('gasto-out', 1500, DateTime(2026, 10, 12)), // + aluguel 1000 → estourou
        tx('sal-nov', 9999, DateTime(2026, 11, 5), type: TransactionType.income), // mês atual: fora
      ],
      receivables: const [],
      personalFixed: fixed,
      paidFor: (m) => {'rent'},
      incomeFor: (m) => m.month == 9 ? (500.0, 0.0) : (0.0, 0.0),
    );
    expect(months.map((m) => m.month.month), [9, 10], reason: 'meses sem renda ficam de fora');
    expect(months[0].leftover, 1300); // 3000 + 500 Fiorino − 1200 − 1000
    expect(months[1].leftover, 0, reason: 'mês no vermelho não conta negativo');
  });

  test('percentual a guardar fica salvo nas configurações da casa (sincroniza)', () async {
    final h = newTestDb('settings', TestClock());
    expect(await h.getReservePercent(), isNull);
    await h.saveReservePercent(0.4);
    expect(await h.getReservePercent(), 0.4);
    await h.close();
  });

  test('em caixa: entrou − o que já saiu até hoje (parcela futura e fixa a pagar não contam)', () {
    final b = computeBudget(
      now: DateTime(2026, 12, 10, 12),
      transactions: [
        tx('sal', 3000, DateTime(2026, 12, 5), type: TransactionType.income),
        tx('mercado', 400, DateTime(2026, 12, 8)),
        tx('parcela', 200, DateTime(2026, 12, 20)), // ainda não saiu
      ],
      receivables: const [],
      personalFixed: const [
        FixedExpense(id: 'rent', description: 'Aluguel', amount: 1000, scope: 'personal'),
        FixedExpense(id: 'luz', description: 'Luz', amount: 150, scope: 'personal'),
      ],
      paidFixedExpenseIds: const {'rent'},
    );
    expect(b.spentToDate, 1400); // mercado + aluguel pago
    expect(b.monthIncome - b.spentToDate, 1600);
    expect(b.monthExpenses, 1600, reason: 'gasto do mês inclui a parcela futura');
  });
}
