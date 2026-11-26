import '../models/fixed_expense.dart';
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
  final double weekSpent;
  final int weeksLeft;

  /// Part of this month's income that is never offered for spending (always left over).
  final double reserve;

  const BudgetSnapshot({
    required this.monthIncome,
    required this.receivablesDue,
    required this.monthExpenses,
    required this.pendingFixed,
    required this.weekSpent,
    required this.weeksLeft,
    this.reserve = 0,
  });

  /// Projection for the month: counts receivables as if they all arrive (used by Planejamento).
  double get available => monthIncome + receivablesDue - monthExpenses - pendingFixed;

  /// Money that is really free: only what already came in, minus everything spent and every
  /// fixed bill still to pay. Receivables only count once they are marked as received, so a
  /// late payment can never turn money you "could spend" into a bill you cannot pay.
  double get safeAvailable => monthIncome - monthExpenses - pendingFixed;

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
}) {
  final today = dateOnly(now);
  final endOfToday = today.add(const Duration(days: 1));
  final monthStart = DateTime(now.year, now.month, 1);
  final nextMonthStart = DateTime(now.year, now.month + 1, 1);
  final weekStart = today.subtract(Duration(days: now.weekday - 1));
  final spendFrom = weekStart.isBefore(monthStart) ? monthStart : weekStart;

  double monthIncome = fiorinoMonthAvailable + studioMonthProlabore;
  double monthExpenses = 0;
  double weekSpent = 0;

  final transactionIds = <String>{};
  for (final t in transactions) {
    transactionIds.add(t.id);
    if (!_inMonth(t.date, now)) continue;
    if (isCardRefund(t)) {
      monthExpenses -= t.amount;
      if (!t.date.isBefore(spendFrom) && t.date.isBefore(endOfToday)) weekSpent -= t.amount;
    } else if (t.type == TransactionType.income) {
      monthIncome += t.amount;
    } else if (isHouseholdExpense(t)) {
      // Future-dated expenses in this month (e.g. installments) are already committed money.
      monthExpenses += t.amount;
      if (!t.date.isBefore(spendFrom) && t.date.isBefore(endOfToday)) weekSpent += t.amount;
    }
  }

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
  for (final fe in personalFixed) {
    if (!fe.isActive) continue;
    if (transactionIds.contains(fixedExpenseTransactionId(fe.id, now))) continue;
    if (paidFixedExpenseIds.contains(fe.id)) {
      monthExpenses += fe.amount;
    } else {
      pendingFixed += fe.amount;
    }
  }

  return BudgetSnapshot(
    monthIncome: roundCents(monthIncome),
    receivablesDue: roundCents(receivablesDue),
    monthExpenses: roundCents(monthExpenses),
    pendingFixed: roundCents(pendingFixed),
    weekSpent: roundCents(weekSpent),
    weeksLeft: weeksLeftInMonth(now),
    reserve: roundCents(monthIncome > 0 ? monthIncome * reservePercent.clamp(0.0, 0.9) : 0),
  );
}
