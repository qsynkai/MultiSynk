import 'package:flutter_test/flutter_test.dart';
import 'package:multisynk/logic/card_bills.dart';
import 'package:multisynk/models/card_bill_payment.dart';
import 'package:multisynk/models/payment_card.dart';
import 'package:multisynk/models/transaction.dart';

Transaction buy(String id, double amount, DateTime date, {String card = 'nu', bool refund = false}) => Transaction(
      id: id,
      description: id,
      amount: amount,
      type: refund ? TransactionType.income : TransactionType.expense,
      date: date,
      paymentMethod: PaymentMethod.credit,
      cardId: card,
    );

void main() {
  // Closes on the 25th, due on the 5th of the NEXT month (most Brazilian cards).
  const nubank = PaymentCard(id: 'nu', name: 'Nubank', closingDay: 25, dueDay: 5);
  // Closes on the 3rd, due on the 10th of the SAME month.
  const itau = PaymentCard(id: 'itau', name: 'Itaú', closingDay: 3, dueDay: 10);

  group('which bill a purchase lands on', () {
    test('closing 25 / due 5: up to the closing day → next month; after → the month after', () {
      expect(nubank.billMonthFor(DateTime(2026, 11, 10)), DateTime(2026, 12));
      expect(nubank.billMonthFor(DateTime(2026, 11, 25, 23, 59)), DateTime(2026, 12));
      expect(nubank.billMonthFor(DateTime(2026, 11, 26)), DateTime(2027, 1));
    });

    test('closing 3 / due 10: bill closes in its own due month', () {
      expect(itau.billMonthFor(DateTime(2026, 11, 2)), DateTime(2026, 11));
      expect(itau.billMonthFor(DateTime(2026, 11, 3, 20)), DateTime(2026, 11));
      expect(itau.billMonthFor(DateTime(2026, 11, 4)), DateTime(2026, 12));
    });

    test('every day of two years belongs to exactly the cycle of the bill it maps to', () {
      for (final card in const [
        nubank,
        itau,
        PaymentCard(id: 'x', name: 'x', closingDay: 31, dueDay: 8),
        PaymentCard(id: 'y', name: 'y', closingDay: 10, dueDay: 10),
      ]) {
        for (var d = DateTime(2026, 1, 1); d.isBefore(DateTime(2028, 1, 1)); d = d.add(const Duration(days: 1))) {
          final noon = DateTime(d.year, d.month, d.day, 12);
          final m = card.billMonthFor(noon);
          final cycle = card.billCycle(m.year, m.month);
          expect(!noon.isBefore(cycle.start) && noon.isBefore(cycle.end), isTrue,
              reason: '${card.closingDay}/${card.dueDay} $noon → bill $m cycle ${cycle.start}..${cycle.end}');
          expect(card.billDueDate(m.year, m.month).isAfter(card.billClosingDate(m.year, m.month)), isTrue);
        }
      }
    });
  });

  group('bill totals', () {
    final txs = [
      buy('tv', 1000, DateTime(2026, 11, 10)),
      buy('late', 200, DateTime(2026, 11, 26)), // next bill
      buy('estorno', 150, DateTime(2026, 11, 12), refund: true),
      buy('other-card', 999, DateTime(2026, 11, 10), card: 'itau'),
      Transaction(id: 'pix', description: 'pix', amount: 50, type: TransactionType.expense, date: DateTime(2026, 11, 10)),
    ];

    test('purchases minus refunds of the cycle, only this card', () {
      expect(cardBillTotal(nubank, txs, 2026, 12), 850);
      expect(cardBillTotal(nubank, txs, 2027, 1), 200);
    });

    test('the bill to pay is the CLOSED one, not the open cycle (old bug showed the open total)', () {
      final now = DateTime(2026, 11, 28, 9); // after closing on the 25th, before due on Dec 5
      final bills = cardBillsAt(nubank, txs, const [], now);
      expect(bills.toPay!.dueDate, DateTime(2026, 12, 5));
      expect(bills.toPay!.total, 850);
      expect(bills.toPay!.isClosedAt(now), isTrue);
      expect(bills.toPay!.daysUntilDueAt(now), 7);
      expect(bills.open.dueDate, DateTime(2027, 1, 5));
      expect(bills.open.total, 200);
      expect(bills.open.isClosedAt(now), isFalse);
      expect(bills.next, same(bills.toPay));
    });

    test('a paid closed bill past its due date drops out; an unpaid one stays as overdue', () {
      final now = DateTime(2026, 12, 8);
      final paid = [
        CardBillPayment(id: cardBillPaymentId('nu', 2026, 12), cardId: 'nu', year: 2026, month: 12, paidAt: DateTime(2026, 12, 4)),
      ];
      expect(cardBillsAt(nubank, txs, paid, now).toPay, isNull);
      final unpaid = cardBillsAt(nubank, txs, const [], now).toPay!;
      expect(unpaid.daysUntilDueAt(now), -3);
      expect(unpaid.isPaid, isFalse);
    });

    test('an adjustment dated with dateInsideCycle lands on that bill even after it closed', () {
      final bill = cardBill(nubank, txs, const [], 2026, 12);
      final d = bill.dateInsideCycle(DateTime(2026, 11, 30));
      expect(nubank.billMonthFor(d), DateTime(2026, 12));
      final adjusted = [...txs, buy('ajuste', 50.0, d, refund: true)];
      expect(cardBillTotal(nubank, adjusted, 2026, 12), 800);
    });

    test('payment ids are deterministic per card and month', () {
      expect(cardBillPaymentId('nu', 2026, 12), 'cbp-nu-2026-12');
    });
  });
}
