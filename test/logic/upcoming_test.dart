import 'package:flutter_test/flutter_test.dart';
import 'package:multisynk/logic/upcoming.dart';
import 'package:multisynk/models/fixed_expense.dart';
import 'package:multisynk/models/fixed_expense_payment.dart';
import 'package:multisynk/models/payment_card.dart';
import 'package:multisynk/models/transaction.dart';

void main() {
  final now = DateTime(2026, 11, 26, 10);
  const card = PaymentCard(id: 'nu', name: 'Nubank', closingDay: 25, dueDay: 5);
  final txs = [
    Transaction(
      id: 'tv', description: 'tv', amount: 1000, type: TransactionType.expense,
      date: DateTime(2026, 11, 10), paymentMethod: PaymentMethod.credit, cardId: 'nu',
    ),
  ];
  const rent = FixedExpense(id: 'rent', description: 'Aluguel', amount: 1500, scope: 'personal', dueDay: 10);
  const net = FixedExpense(id: 'net', description: 'Internet', amount: 100, scope: 'personal', dueDay: 28);
  const netflix = FixedExpense(
    id: 'nf', description: 'Netflix', amount: 40, scope: 'personal', dueDay: 15,
    paymentMethod: PaymentMethod.credit, cardId: 'nu',
  );

  List<UpcomingPayment> run({List<FixedExpensePayment> paid = const []}) => upcomingPayments(
        now: now,
        fixedExpenses: const [rent, net, netflix],
        fixedPayments: paid,
        cards: const [card],
        transactions: txs,
        billPayments: const [],
      );

  test('lists overdue, this-month and next-month items by due date', () {
    final items = run();
    expect(items.map((p) => '${p.title} ${p.dueDate.day}/${p.dueDate.month}').toList(), [
      'Aluguel 10/11', // overdue this month, still unpaid
      'Internet 28/11',
      'Fatura Nubank 5/12',
      'Aluguel 10/12',
      'Internet 28/12',
    ]);
    expect(items.first.isOverdueAt(now), isTrue);
    expect(items.first.daysUntilAt(now), -16);
    expect(items[2].amount, 1000);
    expect(items[2].isEstimate, isFalse);
  });

  test('paying this month moves the item to next month', () {
    final items = run(paid: [
      FixedExpensePayment(id: 'fep-rent-2026-11', fixedExpenseId: 'rent', year: 2026, month: 11, paidAt: now),
    ]);
    expect(items.where((p) => p.refId == 'rent').map((p) => p.month), [12]);
  });

  test('fixed expenses charged on a card are not listed twice (they are inside the bill)', () {
    expect(run().any((p) => p.refId == 'nf'), isFalse);
  });

  test('labels are plain Portuguese', () {
    expect(dueLabel(-3), 'Atrasada 3 dias');
    expect(dueLabel(-1), 'Venceu ontem');
    expect(dueLabel(0), 'Vence hoje');
    expect(dueLabel(1), 'Amanhã');
    expect(dueLabel(9), 'Em 9 dias');
  });
}
