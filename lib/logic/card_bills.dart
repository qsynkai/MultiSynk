import 'package:flutter/material.dart' show DateTimeRange;
import '../models/card_bill_payment.dart';
import '../models/payment_card.dart';
import '../models/transaction.dart';
import 'money.dart';

/// Deterministic id of the "bill paid" record: marking the same bill on two phones
/// must produce one row, and un-marking must remove it everywhere.
String cardBillPaymentId(String cardId, int year, int month) => 'cbp-$cardId-$year-$month';

/// One credit card bill (fatura), identified by the month it is due in.
class CardBill {
  final PaymentCard card;
  final int year;
  final int month;
  final DateTime dueDate;
  final DateTime closingDate;
  final DateTimeRange cycle;

  /// Purchases minus refunds/credits charged to this bill.
  final double total;
  final CardBillPayment? payment;

  const CardBill({
    required this.card,
    required this.year,
    required this.month,
    required this.dueDate,
    required this.closingDate,
    required this.cycle,
    required this.total,
    this.payment,
  });

  bool get isPaid => payment != null;

  /// Closed bills can no longer receive purchases; their total is final.
  bool isClosedAt(DateTime now) => !now.isBefore(cycle.end);

  int daysUntilDueAt(DateTime now) => dueDate.difference(dateOnly(now)).inDays;

  /// A date inside this bill's cycle, as close to [now] as possible. Used to place
  /// adjustments so they land on this bill and not on the next one.
  DateTime dateInsideCycle(DateTime now) {
    if (now.isBefore(cycle.start)) return cycle.start;
    if (!now.isBefore(cycle.end)) return cycle.end.subtract(const Duration(minutes: 1));
    return now;
  }
}

/// Card charges: expenses add to the bill, incomes on the card (estornos, ajustes) subtract.
double cardBillTotal(PaymentCard card, List<Transaction> transactions, int year, int month) {
  final cycle = card.billCycle(year, month);
  var total = 0.0;
  for (final t in transactions) {
    if (t.cardId != card.id) continue;
    if (t.date.isBefore(cycle.start) || !t.date.isBefore(cycle.end)) continue;
    total += t.type == TransactionType.expense ? t.amount : -t.amount;
  }
  return roundCents(total);
}

CardBill cardBill(
  PaymentCard card,
  List<Transaction> transactions,
  List<CardBillPayment> payments,
  int year,
  int month,
) {
  final ref = DateTime(year, month);
  final y = ref.year, m = ref.month;
  CardBillPayment? payment;
  for (final p in payments) {
    if (p.cardId == card.id && p.year == y && p.month == m) {
      payment = p;
      break;
    }
  }
  return CardBill(
    card: card,
    year: y,
    month: m,
    dueDate: card.billDueDate(y, m),
    closingDate: card.billClosingDate(y, m),
    cycle: card.billCycle(y, m),
    total: cardBillTotal(card, transactions, y, m),
    payment: payment,
  );
}

/// The bills that matter today for a card:
/// - [open]: still receiving purchases (closes in the future);
/// - [toPay]: the last closed bill, while it is unpaid or not yet due.
class CardBillsNow {
  final CardBill open;
  final CardBill? toPay;
  const CardBillsNow(this.open, this.toPay);

  /// The bill the user has to act on next.
  CardBill get next => toPay ?? open;
}

CardBillsNow cardBillsAt(
  PaymentCard card,
  List<Transaction> transactions,
  List<CardBillPayment> payments,
  DateTime now,
) {
  final openMonth = card.billMonthFor(now);
  final open = cardBill(card, transactions, payments, openMonth.year, openMonth.month);
  final closed = cardBill(card, transactions, payments, openMonth.year, openMonth.month - 1);
  final today = dateOnly(now);
  // Show the closed bill while it has something to pay (or was just paid), until its due date
  // passes — and after that only if it is still unpaid. An empty bill (R$ 0) is never "to pay".
  final hasContent = closed.total > 0 || closed.isPaid;
  final stillRelevant = hasContent && (!closed.dueDate.isBefore(today) || !closed.isPaid);
  return CardBillsNow(open, stillRelevant ? closed : null);
}
