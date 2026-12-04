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

  /// What the couple's daily minimum still brings in this month.
  final double expected;

  /// Cash on hand + expected − fixed bills still to pay.
  final double projectedEnd;

  /// Working days of minimum income that cover a negative week (0 when not negative).
  final int daysToCoverWeek;

  final OutlookMood mood;

  const MonthOutlook({
    required this.workdaysLeft,
    required this.expected,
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
}) {
  final from = launchedToday ? DateTime(now.year, now.month, now.day + 1) : now;
  final days = from.month != now.month ? 0 : workdaysUntilMonthEnd(from);
  final expected = dailyMin > 0 ? dailyMin * days : 0.0;
  final projected = cashOnHand + expected - pendingFixed;
  final cover = weeklyBudget < 0 && dailyMin > 0 ? (weeklyBudget.abs() / dailyMin).ceil() : 0;
  final mood = projected < 0
      ? OutlookMood.tight
      : (weeklyBudget < 0 || cashOnHand < 0)
          ? OutlookMood.onTrack
          : OutlookMood.calm;
  return MonthOutlook(
    workdaysLeft: days,
    expected: (expected * 100).round() / 100,
    projectedEnd: (projected * 100).round() / 100,
    daysToCoverWeek: math.max(0, cover),
    mood: mood,
  );
}
