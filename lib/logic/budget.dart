import '../models/card_bill_payment.dart';
import '../models/fixed_expense.dart';
import '../models/payment_card.dart';
import '../models/receivable.dart';
import '../models/transaction.dart';
import 'money.dart';

const merivaId = 'meriva-001';

/// Household expenses: everything except business vehicles (the Fiorino is tracked on its own
/// screen) and Studio mirrors — a Studio expense already lowers the pró-labore that counts as
/// income, so counting its card-bill mirror again would charge it twice.
bool isHouseholdExpense(Transaction t) =>
    t.type == TransactionType.expense &&
    (t.vehicleId == null || t.vehicleId == merivaId) &&
    t.studioEntryId == null;

/// Money back on a card (estorno, bill adjustment): it lowers spending, it is not income.
bool isCardRefund(Transaction t) => t.type == TransactionType.income && t.cardId != null;

String fixedExpenseTransactionId(String fixedId, DateTime month) => 'fe-$fixedId-${month.year}-${month.month}';

bool _inMonth(DateTime d, DateTime ref) => d.year == ref.year && d.month == ref.month;

class BudgetSnapshot {
  final double monthIncome;
  final double receivablesDue;
  final double monthExpenses;
  final double pendingFixed;

  /// Card bills due this month that are not paid yet (purchases count in the month their
  /// bill is due, not on the day of the purchase).
  final double pendingCards;
  final double weekSpent;
  final int weeksLeft;

  /// Expenses of the month already dated up to today (paid fixed bills included).
  final double spentToDate;

  /// All fixed bills of the month (paid or still to pay).
  final double fixedTotal;

  /// Part of the month's leftover (income − fixed bills) that is never offered for spending:
  /// it is saved for financial progress. Variable spending never shrinks it.
  final double reserve;

  const BudgetSnapshot({
    required this.monthIncome,
    required this.receivablesDue,
    required this.monthExpenses,
    required this.pendingFixed,
    this.pendingCards = 0,
    required this.weekSpent,
    required this.weeksLeft,
    this.spentToDate = 0,
    this.fixedTotal = 0,
    this.reserve = 0,
  });

  /// What is left of the income after the month's fixed bills — the base of the reserve.
  double get leftoverAfterBills => monthIncome - fixedTotal > 0 ? monthIncome - fixedTotal : 0;

  /// Projection for the month: counts receivables as if they all arrive (used by Planejamento).
  double get available => monthIncome + receivablesDue - monthExpenses - pendingFixed - pendingCards;

  /// Everything still to pay this month: fixed bills + card bills.
  double get pendingBills => pendingFixed + pendingCards;

  /// Money that is really free: only what already came in, minus everything spent and every
  /// fixed bill still to pay. Receivables only count once they are marked as received, so a
  /// late payment can never turn money you "could spend" into a bill you cannot pay.
  double get safeAvailable => monthIncome - monthExpenses - pendingFixed - pendingCards;

  /// Free money minus the reserve: what can be spent in the rest of the month while bills stay
  /// covered AND the reserve is left over at the end.
  double get spendable => safeAvailable - reserve;

  /// What can still be spent this week: [spendable] as it stood at the start of the week, split
  /// evenly over the calendar weeks left (this one included), minus what was spent this week.
  double get weeklyBudget => roundCents((spendable + weekSpent) / weeksLeft - weekSpent);

  /// How much more per week the receivables of this month would free once they arrive.
  double get weeklyIfReceived => roundCents(receivablesDue / weeksLeft);
}

/// Calendar weeks (Monday..Sunday) still touching this month, counting the current one.
/// Sunday the 25th of a 31-day month → 2 (this Sunday + the week of 26..31), never 1, so the
/// rest of the month is not released in a single day.
int weeksLeftInMonth(DateTime now) {
  final daysLeft = daysInMonth(now.year, now.month) - now.day + 1;
  final daysBeforeTodayInWeek = now.weekday - DateTime.monday; // 0 on Monday .. 6 on Sunday
  return ((daysLeft + daysBeforeTodayInWeek + 6) ~/ 7).clamp(1, 6);
}

BudgetSnapshot computeBudget({
  required DateTime now,
  required List<Transaction> transactions,
  required List<Receivable> receivables,
  required List<FixedExpense> personalFixed,
  Set<String> paidFixedExpenseIds = const {},
  double fiorinoMonthAvailable = 0,
  double studioMonthProlabore = 0,
  bool includeOverdueReceivables = true,
  double reservePercent = 0,
  List<PaymentCard> cards = const [],
  List<CardBillPayment> billPayments = const [],
}) {
  final today = dateOnly(now);
  final cardById = {for (final c in cards) c.id: c};
  bool billPaid(String cardId, DateTime billMonth) => billPayments.any(
      (p) => p.cardId == cardId && p.year == billMonth.year && p.month == billMonth.month);
  final openBills = <String, double>{};
  final endOfToday = today.add(const Duration(days: 1));
  final monthStart = DateTime(now.year, now.month, 1);
  final nextMonthStart = DateTime(now.year, now.month + 1, 1);
  final weekStart = today.subtract(Duration(days: now.weekday - 1));
  final spendFrom = weekStart.isBefore(monthStart) ? monthStart : weekStart;

  double monthIncome = fiorinoMonthAvailable + studioMonthProlabore;
  double monthExpenses = 0;
  double weekSpent = 0;
  double spentToDate = 0;

  final transactionIds = <String>{};
  for (final t in transactions) {
    transactionIds.add(t.id);
    // Credit card: the purchase (or refund) belongs to the month its bill is due. Paid bill =
    // money that left; unpaid = still to pay, like a fixed bill.
    final card = t.cardId == null ? null : cardById[t.cardId];
    if (card != null && (isHouseholdExpense(t) || isCardRefund(t))) {
      final billMonth = card.billMonthFor(t.date);
      final value = isCardRefund(t) ? -t.amount : t.amount;
      // Last month's bill still unpaid: overdue, so it is still owed now.
      final lastMonth = DateTime(now.year, now.month - 1);
      final overdue = _inMonth(billMonth, lastMonth) && !billPaid(card.id, billMonth);
      if (!overdue && !_inMonth(billMonth, now)) continue;
      if (!overdue && billPaid(card.id, billMonth)) {
        monthExpenses += value;
        spentToDate += value;
      } else {
        // Summed per bill: a bill that is only a refund/credit is nothing to pay.
        final key = '${card.id}-${billMonth.year}-${billMonth.month}';
        openBills[key] = (openBills[key] ?? 0) + value;
      }
      continue;
    }
    if (!_inMonth(t.date, now)) continue;
    if (isCardRefund(t)) {
      monthExpenses -= t.amount;
      if (t.date.isBefore(endOfToday)) spentToDate -= t.amount;
      if (!t.date.isBefore(spendFrom) && t.date.isBefore(endOfToday)) weekSpent -= t.amount;
    } else if (t.type == TransactionType.income) {
      monthIncome += t.amount;
    } else if (isHouseholdExpense(t)) {
      // Future-dated expenses in this month (e.g. installments) are already committed money.
      monthExpenses += t.amount;
      if (t.date.isBefore(endOfToday)) spentToDate += t.amount;
      if (!t.date.isBefore(spendFrom) && t.date.isBefore(endOfToday)) weekSpent += t.amount;
    }
  }

  final pendingCards = openBills.values.fold(0.0, (s, v) => s + (v > 0 ? v : 0));

  // Receivables still to come in this month (and, for the current month, overdue ones).
  final receivablesDue = receivables
      .where((r) =>
          r.status != ReceivableStatus.received &&
          r.expectedDate.isBefore(nextMonthStart) &&
          (includeOverdueReceivables || !r.expectedDate.isBefore(monthStart)))
      .fold(0.0, (s, r) => s + r.amountToReceive);

  // Each active fixed expense counts exactly once in the month:
  // - applied (its "fe-" transaction exists): already inside monthExpenses;
  // - marked paid but not applied: spent, so it goes into monthExpenses;
  // - neither: still to pay → pendingFixed.
  var pendingFixed = 0.0;
  var fixedTotal = 0.0;
  for (final fe in personalFixed) {
    if (!fe.isActive) continue;
    fixedTotal += fe.amount;
    if (transactionIds.contains(fixedExpenseTransactionId(fe.id, now))) continue;
    if (paidFixedExpenseIds.contains(fe.id)) {
      monthExpenses += fe.amount;
      spentToDate += fe.amount;
    } else {
      pendingFixed += fe.amount;
    }
  }

  return BudgetSnapshot(
    monthIncome: roundCents(monthIncome),
    receivablesDue: roundCents(receivablesDue),
    monthExpenses: roundCents(monthExpenses),
    pendingFixed: roundCents(pendingFixed),
    pendingCards: roundCents(pendingCards),
    weekSpent: roundCents(weekSpent),
    weeksLeft: weeksLeftInMonth(now),
    spentToDate: roundCents(spentToDate),
    fixedTotal: roundCents(fixedTotal),
    reserve: roundCents(monthIncome > fixedTotal ? (monthIncome - fixedTotal) * reservePercent.clamp(0.0, 0.9) : 0),
  );
}


/// What really was left over in a closed month (never negative).
class MonthSaving {
  final DateTime month;
  final double leftover;
  const MonthSaving(this.month, this.leftover);
}

/// Leftover of each closed month of [now]'s year that had income: income that came in −
/// everything spent − fixed bills. [incomeFor] gives the business income (Fiorino received,
/// Studio pró-labore, Loja withdrawal) of a month; [paidFor] the fixed bills marked paid.
List<MonthSaving> closedMonthSavings({
  required DateTime now,
  required List<Transaction> transactions,
  required List<Receivable> receivables,
  required List<FixedExpense> personalFixed,
  required Set<String> Function(DateTime month) paidFor,
  required (double fiorino, double studio) Function(DateTime month) incomeFor,
  List<PaymentCard> cards = const [],
  List<CardBillPayment> billPayments = const [],
}) {
  final result = <MonthSaving>[];
  for (var m = 1; m < now.month; m++) {
    final month = DateTime(now.year, m);
    final (fiorino, studio) = incomeFor(month);
    final b = computeBudget(
      now: DateTime(now.year, m, daysInMonth(now.year, m), 23),
      transactions: transactions,
      receivables: receivables,
      personalFixed: personalFixed,
      paidFixedExpenseIds: paidFor(month),
      fiorinoMonthAvailable: fiorino,
      studioMonthProlabore: studio,
      includeOverdueReceivables: false,
      cards: cards,
      billPayments: billPayments,
    );
    if (b.monthIncome <= 0) continue;
    result.add(MonthSaving(month, b.safeAvailable > 0 ? b.safeAvailable : 0));
  }
  return result;
}
