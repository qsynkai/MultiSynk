import '../models/card_bill_payment.dart';
import '../models/fixed_expense.dart';
import '../models/fixed_expense_payment.dart';
import '../models/payment_card.dart';
import '../models/transaction.dart';
import 'card_bills.dart';
import 'money.dart';

enum UpcomingKind { fixed, cardBill }

/// Something that has to be paid on a date: a fixed expense of a month or a card bill.
class UpcomingPayment {
  final UpcomingKind kind;
  final String refId; // fixed expense id or card id
  final String title;
  final double amount;
  final DateTime dueDate;
  final int year; // month the payment belongs to (fixed) / is due in (card)
  final int month;
  final bool isPaid;

  /// Card bill still open: purchases can still be added, the amount may grow.
  final bool isEstimate;
  final bool isStudio;
  final String? color;

  const UpcomingPayment({
    required this.kind,
    required this.refId,
    required this.title,
    required this.amount,
    required this.dueDate,
    required this.year,
    required this.month,
    this.isPaid = false,
    this.isEstimate = false,
    this.isStudio = false,
    this.color,
  });

  String get key => '${kind.name}:$refId:$year-$month';

  int daysUntilAt(DateTime now) => dueDate.difference(dateOnly(now)).inDays;
  bool isOverdueAt(DateTime now) => !isPaid && daysUntilAt(now) < 0;
}

/// Short Portuguese label for how far a due date is ("Hoje", "Amanhã", "Em 3 dias", "Atrasada 2 dias").
String dueLabel(int days) {
  if (days < -1) return 'Atrasada ${-days} dias';
  if (days == -1) return 'Venceu ontem';
  if (days == 0) return 'Vence hoje';
  if (days == 1) return 'Amanhã';
  return 'Em $days dias';
}

/// Unpaid payments from the start of the current month up to [horizonDays] ahead, by due date.
/// Overdue items of the current month stay listed until marked paid.
/// Fixed expenses charged on a card are left out: they are paid through that card's bill.
List<UpcomingPayment> upcomingPayments({
  required DateTime now,
  required List<FixedExpense> fixedExpenses,
  required List<FixedExpensePayment> fixedPayments,
  required List<PaymentCard> cards,
  required List<Transaction> transactions,
  required List<CardBillPayment> billPayments,
  int horizonDays = 35,
  bool includePaid = false,
}) {
  final today = dateOnly(now);
  final horizon = today.add(Duration(days: horizonDays));
  final monthStart = DateTime(today.year, today.month, 1);
  final items = <UpcomingPayment>[];

  bool fixedPaid(String id, int y, int m) =>
      fixedPayments.any((p) => p.fixedExpenseId == id && p.year == y && p.month == m);

  for (final fe in fixedExpenses) {
    if (!fe.isActive || fe.isOnCard) continue;
    for (var offset = 0; offset <= 2; offset++) {
      final ref = DateTime(today.year, today.month + offset);
      final due = DateTime(ref.year, ref.month, fe.dueDay.clamp(1, daysInMonth(ref.year, ref.month)));
      if (due.isAfter(horizon)) break;
      final paid = fixedPaid(fe.id, ref.year, ref.month);
      if (paid && !includePaid) continue;
      items.add(UpcomingPayment(
        kind: UpcomingKind.fixed,
        refId: fe.id,
        title: fe.description,
        amount: fe.amount,
        dueDate: due,
        year: ref.year,
        month: ref.month,
        isPaid: paid,
        isStudio: fe.scope == 'studio',
      ));
    }
  }

  for (final card in cards) {
    final bills = cardBillsAt(card, transactions, billPayments, now);
    for (final bill in [bills.toPay, bills.open]) {
      if (bill == null || bill.total <= 0) continue;
      if (bill.isPaid && !includePaid) continue;
      if (bill.dueDate.isAfter(horizon)) continue;
      if (bill.dueDate.isBefore(monthStart) && bill.isPaid) continue;
      items.add(UpcomingPayment(
        kind: UpcomingKind.cardBill,
        refId: card.id,
        title: 'Fatura ${card.name}',
        amount: bill.total,
        dueDate: bill.dueDate,
        year: bill.year,
        month: bill.month,
        isPaid: bill.isPaid,
        isEstimate: !bill.isClosedAt(now),
        color: card.color,
      ));
    }
  }

  items.sort((a, b) {
    final c = a.dueDate.compareTo(b.dueDate);
    return c != 0 ? c : b.amount.compareTo(a.amount);
  });
  return items;
}
