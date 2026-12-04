import 'package:flutter_test/flutter_test.dart';
import 'package:multisynk/logic/outlook.dart';

void main() {
  test('workdays skip Sundays', () {
    // Dec 2026: Fri 4 → 31 has 28 days, Sundays 6,13,20,27.
    expect(workdaysUntilMonthEnd(DateTime(2026, 12, 4)), 24);
    expect(workdaysSoFar(DateTime(2026, 12, 4)), 4);
  });

  test('negative week read against the daily minimum', () {
    final o = monthOutlook(
      now: DateTime(2026, 12, 4, 10),
      dailyMin: 300,
      cashOnHand: -200,
      pendingFixed: 1500,
      weeklyBudget: -450,
      launchedToday: false,
    );
    expect(o.workdaysLeft, 24);
    expect(o.expected, 7200);
    expect(o.projectedEnd, 5500);
    expect(o.daysToCoverWeek, 2);
    expect(o.mood, OutlookMood.onTrack);
  });

  test('today does not count again once launched', () {
    final o = monthOutlook(
      now: DateTime(2026, 12, 31, 20),
      dailyMin: 300,
      cashOnHand: 100,
      pendingFixed: 0,
      weeklyBudget: 50,
      launchedToday: true,
    );
    expect(o.workdaysLeft, 0);
    expect(o.mood, OutlookMood.calm);
  });

  test('active cofrinhos are taken out of what is still to come', () {
    final o = monthOutlook(
      now: DateTime(2026, 12, 4, 10),
      dailyMin: 500,
      cashOnHand: 0,
      pendingFixed: 0,
      weeklyBudget: -600,
      launchedToday: false,
      netShare: 0.6,
    );
    expect(o.grossExpected, 12000);
    expect(o.expected, 7200);
    expect(o.daysToCoverWeek, 2); // 600 / (500 × 0.6)
  });

  test('without a daily minimum nothing is projected', () {
    final o = monthOutlook(
      now: DateTime(2026, 12, 4),
      dailyMin: 0,
      cashOnHand: 100,
      pendingFixed: 300,
      weeklyBudget: -10,
      launchedToday: false,
    );
    expect(o.expected, 0);
    expect(o.mood, OutlookMood.tight);
  });
}
