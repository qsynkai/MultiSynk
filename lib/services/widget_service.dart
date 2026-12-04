import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';
import '../logic/upcoming.dart';
import '../models/week_item.dart';

/// Pushes the home-screen numbers to the Android widget.
///
/// Payments go as a JSON list with raw due dates (yyyy-MM-dd); the widget computes
/// "Hoje / Amanhã / Em 3 dias / Atrasada" itself on every refresh, so the countdown stays
/// right even when the app has not been opened for days.
class WidgetService {
  static final _fmt = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$ ');
  static final _day = DateFormat('yyyy-MM-dd');
  static String? _lastSignature;

  static Future<void> update({
    required double weeklyBudget,
    required double receivables,
    required double monthExpenses,
    required double pendingFixed,
    required double available,
    double reserve = 0,
    double? cashOnHand,
    int meterUsed = -1,
    int meterReserveEnd = -1,
    String weekUntil = '',
    double? fiorinoToday,
    List<String> topTasks = const [],
    List<UpcomingPayment> payments = const [],
  }) async {
    if (kIsWeb) return;

    final now = DateTime.now();
    final weekTotal = payments.where((p) => p.daysUntilAt(now) <= 7).fold(0.0, (s, p) => s + p.amount);
    final overdue = payments.where((p) => p.isOverdueAt(now)).length;

    final data = <String, String>{
      'weekly_budget': _fmt.format(weeklyBudget),
      'budget_negative': weeklyBudget < 0 ? '1' : '0',
      'available': _fmt.format(available),
      'available_negative': available < 0 ? '1' : '0',
      'reserve': reserve > 0 ? _fmt.format(reserve) : '',
      'cash': cashOnHand == null ? '' : 'em caixa ${_fmt.format(cashOnHand)}',
      'cash_negative': (cashOnHand ?? 0) < 0 ? '1' : '0',
      'meter_used': '$meterUsed',
      'meter_reserve': '$meterReserveEnd',
      'week_until': weekUntil,
      'receivables': _fmt.format(receivables),
      'month_expenses': _fmt.format(monthExpenses),
      'pending_fixed': pendingFixed > 0 ? '${_fmt.format(pendingFixed)} em fixas e faturas a pagar' : '',
      'fiorino_today': fiorinoToday != null ? _fmt.format(fiorinoToday) : '',
      'task_1': topTasks.isNotEmpty ? topTasks[0] : '',
      'task_2': topTasks.length > 1 ? topTasks[1] : '',
      'task_3': topTasks.length > 2 ? topTasks[2] : '',
      'pay_count': '${payments.length}',
      'pay_week_total': _fmt.format(weekTotal),
      'pay_overdue': '$overdue',
    };
    // The most urgent payment gets the highlight box; the agenda lists everything after it
    // (overdue + next ~2 months) so no date is forgotten.
    final next = payments.isEmpty ? null : payments.first;
    data['next_title'] = next == null ? '' : (next.kind == UpcomingKind.cardBill && next.isEstimate ? '${next.title} (aberta)' : next.title);
    data['next_amount'] = next == null ? '' : _fmt.format(next.amount);
    data['next_due'] = next == null ? '' : _day.format(next.dueDate);
    data['next_card'] = next?.kind == UpcomingKind.cardBill ? '1' : '0';
    data['payments_json'] = jsonEncode([
      for (final p in payments.skip(1))
        {
          't': p.title,
          'a': _fmt.format(p.amount),
          'd': _day.format(p.dueDate),
          'c': p.kind == UpcomingKind.cardBill,
          'e': p.kind == UpcomingKind.cardBill && p.isEstimate,
        }
    ]);

    final signature = data.values.join('|');
    if (signature == _lastSignature) return;
    _lastSignature = signature;

    try {
      for (final e in data.entries) {
        await HomeWidget.saveWidgetData<String>(e.key, e.value);
      }
      await HomeWidget.saveWidgetData<String>('updated_at', DateFormat('dd/MM HH:mm').format(now));
      await HomeWidget.updateWidget(androidName: 'BudgetWidget');
    } catch (_) {}
  }

  static String? _lastWeekSignature;

  /// Pushes the weekly planner to the "Semana" widget: items keyed by day (yyyy-MM-dd)
  /// from this Monday to four weeks ahead. The widget picks the current week itself, so it
  /// rolls over to the next week on Monday even if the app was not opened.
  static Future<void> updateWeek(List<WeekItem> items) async {
    if (kIsWeb) return;
    final monday = weekStart(DateTime.now());
    final end = monday.add(const Duration(days: 35));
    final byDay = <String, List<Map<String, Object?>>>{};
    final sorted = [...items]..sort((a, b) => (a.time ?? '99:99').compareTo(b.time ?? '99:99'));
    for (final i in sorted) {
      if (i.date.isBefore(monday) || !i.date.isBefore(end)) continue;
      byDay.putIfAbsent(dayKey(i.date), () => []).add({'t': i.title, 'h': i.time, 'k': i.kind.name, 'd': i.done});
    }
    final json = jsonEncode(byDay);
    if (json == _lastWeekSignature) return;
    _lastWeekSignature = json;
    try {
      await HomeWidget.saveWidgetData<String>('week_json', json);
      await HomeWidget.updateWidget(androidName: 'WeekWidget');
    } catch (_) {}
  }
}
