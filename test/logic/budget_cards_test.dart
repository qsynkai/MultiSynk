import 'package:flutter_test/flutter_test.dart';
import 'package:multisynk/logic/budget.dart';
import 'package:multisynk/models/card_bill_payment.dart';
import 'package:multisynk/models/payment_card.dart';
import 'package:multisynk/models/transaction.dart';

// Closes on the 3rd, due on the 10th: a purchase on Nov 20 is on the December bill;
// a purchase on Dec 5 is on the January bill.
const card = PaymentCard(id: 'c1', name: 'Nubank', closingDay: 3, dueDay: 10);

Transaction buy(String id, double amount, DateTime date) => Transaction(
    id: id, description: id, amount: amount, type: TransactionType.expense, date: date, cardId: 'c1');

CardBillPayment paid(int year, int month) =>
    CardBillPayment(id: 'p$year$month', cardId: 'c1', year: year, month: month, paidAt: DateTime(year, month, 10));

void main() {
  final now = DateTime(2026, 12, 6, 12);

  BudgetSnapshot run(List<Transaction> tx, [List<CardBillPayment> payments = const []]) => computeBudget(
        now: now,
        transactions: tx,
        receivables: const [],
        personalFixed: const [],
        fiorinoMonthAvailable: 3000,
        cards: const [card],
        billPayments: payments,
      );

  test('this month’s bill (last month’s purchases) is still to pay', () {
    final b = run([buy('a', 400, DateTime(2026, 11, 20))]);
    expect(b.pendingCards, 400);
    expect(b.monthExpenses, 0);
    expect(b.safeAvailable, 2600);
  });

  test('once the bill is marked paid it becomes money spent', () {
    final b = run([buy('a', 400, DateTime(2026, 11, 20))], [paid(2026, 12)]);
    expect(b.pendingCards, 0);
    expect(b.monthExpenses, 400);
    expect(b.spentToDate, 400);
    expect(b.safeAvailable, 2600);
  });

  test('a purchase today goes to next month’s bill, not this month', () {
    final b = run([buy('b', 250, DateTime(2026, 12, 5))]);
    expect(b.pendingCards, 0);
    expect(b.monthExpenses, 0);
  });

  test('last month’s bill left unpaid is still owed', () {
    final b = run([buy('c', 300, DateTime(2026, 10, 25))]); // November bill
    expect(b.pendingCards, 300);
  });

  test('an unpaid bill that is only a refund owes nothing', () {
    final refund = Transaction(
        id: 'r', description: 'estorno', amount: 160, type: TransactionType.income, date: DateTime(2026, 10, 25), cardId: 'c1');
    final b = run([refund, buy('e', 200, DateTime(2026, 11, 20))]);
    expect(b.pendingCards, 200);
  });

  test('without cards nothing changes (purchase counts on its date)', () {
    final b = computeBudget(
      now: now,
      transactions: [buy('d', 100, DateTime(2026, 12, 2))],
      receivables: const [],
      personalFixed: const [],
    );
    expect(b.monthExpenses, 100);
    expect(b.pendingCards, 0);
  });
}
