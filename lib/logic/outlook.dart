import 'dart:math' as math;

/// Working days (Monday to Saturday) from [from] to the end of its month, both included.
int workdaysUntilMonthEnd(DateTime from) {
  final start = DateTime(from.year, from.month, from.day);
  final last = DateTime(from.year, from.month + 1, 0).day;
  var n = 0;
  for (var d = start.day; d <= last; d++) {
    if (DateTime(from.year, from.month, d).weekday != DateTime.sunday) n++;
  }
  return n;
}

/// Working days (Monday to Saturday) from the 1st of [now]'s month up to [now], both included.
int workdaysSoFar(DateTime now) {
  var n = 0;
  for (var d = 1; d <= now.day; d++) {
    if (DateTime(now.year, now.month, d).weekday != DateTime.sunday) n++;
  }
  return n;
}

enum OutlookMood { calm, onTrack, tight }

/// The home "Análise do mês": the month read with what still comes in, not only what
/// already did. Numbers only; the screen words them.
class MonthOutlook {
  /// Working days still ahead (today counts while nothing was launched today).
  final int workdaysLeft;

  /// What the couple's daily minimum still brings in this month, after the cofrinhos.
  final double expected;

  /// Same, before the cofrinhos (the minimum as typed × working days).
  final double grossExpected;

  /// Share of the gross that reaches the house (1 = cofrinhos off).
  final double netShare;

  /// Cash on hand + expected − fixed bills still to pay.
  final double projectedEnd;

  /// Working days of minimum income that cover a negative week (0 when not negative).
  final int daysToCoverWeek;

  final OutlookMood mood;

  const MonthOutlook({
    required this.workdaysLeft,
    required this.expected,
    this.grossExpected = 0,
    this.netShare = 1,
    required this.projectedEnd,
    required this.daysToCoverWeek,
    required this.mood,
  });
}

MonthOutlook monthOutlook({
  required DateTime now,
  required double dailyMin,
  required double cashOnHand,
  required double pendingFixed,
  required double weeklyBudget,
  required bool launchedToday,
  double netShare = 1,
}) {
  final share = netShare.clamp(0.0, 1.0);
  final from = launchedToday ? DateTime(now.year, now.month, now.day + 1) : now;
  final days = from.month != now.month ? 0 : workdaysUntilMonthEnd(from);
  final gross = dailyMin > 0 ? dailyMin * days : 0.0;
  final expected = gross * share;
  final projected = cashOnHand + expected - pendingFixed;
  final perDay = dailyMin * share;
  final cover = weeklyBudget < 0 && perDay > 0 ? (weeklyBudget.abs() / perDay).ceil() : 0;
  final mood = projected < 0
      ? OutlookMood.tight
      : (weeklyBudget < 0 || cashOnHand < 0)
          ? OutlookMood.onTrack
          : OutlookMood.calm;
  return MonthOutlook(
    workdaysLeft: days,
    expected: (expected * 100).round() / 100,
    grossExpected: (gross * 100).round() / 100,
    netShare: share.toDouble(),
    projectedEnd: (projected * 100).round() / 100,
    daysToCoverWeek: math.max(0, cover),
    mood: mood,
  );
}
