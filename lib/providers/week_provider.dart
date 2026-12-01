import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../database/database_helper.dart';
import '../models/week_item.dart';
import '../services/notification_service.dart';
import '../services/widget_service.dart';

class WeekState {
  /// Stored items: one-offs and weekly series.
  final List<WeekItem> items;
  const WeekState({this.items = const []});

  static int _order(WeekItem a, WeekItem b) {
    if (a.done != b.done) return a.done ? 1 : -1;
    return (a.time ?? '99:99').compareTo(b.time ?? '99:99');
  }

  /// What happens on [day]: one-offs of that day + that day's copy of each weekly event.
  List<WeekItem> on(DateTime day) {
    final d = dayOnly(day);
    return [for (final i in items) if (i.occursOn(d)) i.occurrence(d)]..sort(_order);
  }

  /// Every occurrence from [from] (inclusive) for [days] days, by day.
  List<WeekItem> occurrences(DateTime from, int days) {
    final start = dayOnly(from);
    return [for (var k = 0; k < days; k++) ...on(start.add(Duration(days: k)))];
  }

  /// Occurrences of the week starting on [monday].
  List<WeekItem> week(DateTime monday) => occurrences(monday, 7);

  /// Open one-off items scheduled after the week starting on [monday] (weekly events would
  /// repeat forever, so they are not listed here).
  List<WeekItem> after(DateTime monday) {
    final end = monday.add(const Duration(days: 7));
    return items.where((i) => !i.weekly && !i.date.isBefore(end) && !i.done).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
  }

  /// Fixed weekly events, for the "Fixos da semana" list.
  List<WeekItem> get weeklySeries => items.where((i) => i.weekly).toList()
    ..sort((a, b) => a.date.weekday != b.date.weekday ? a.date.weekday.compareTo(b.date.weekday) : _order(a, b));
}

class WeekNotifier extends StateNotifier<WeekState> {
  WeekNotifier() : super(const WeekState()) {
    load();
  }

  Future<void> load() async {
    final items = await DatabaseHelper.instance.getWeekItems();
    if (!mounted) return;
    state = WeekState(items: items);
    await refreshOutputs();
  }

  /// Widget + reminders, from the expanded occurrences.
  Future<void> refreshOutputs() async {
    final from = weekStart(DateTime.now());
    final occ = state.occurrences(from, 35);
    await WidgetService.updateWeek(occ);
    await NotificationService.syncWeekReminders(occ);
  }

  Future<void> add({
    required String title,
    required DateTime date,
    WeekKind kind = WeekKind.tarefa,
    String? time,
    String? notes,
    bool weekly = false,
  }) async {
    String? who;
    try {
      who = (await SharedPreferences.getInstance()).getString('logged_user');
    } catch (_) {}
    await DatabaseHelper.instance.saveWeekItem(WeekItem(
      id: const Uuid().v4(),
      date: dayOnly(date),
      title: title,
      kind: kind,
      time: time,
      notes: notes,
      createdBy: who,
      createdAt: DateTime.now(),
      weekly: weekly,
    ));
    await load();
  }

  Future<void> save(WeekItem item) async {
    await DatabaseHelper.instance.saveWeekItem(item.series);
    await load();
  }

  /// Done / not done. For a weekly event only that day changes.
  Future<void> toggle(WeekItem item) {
    if (!item.weekly) return save(item.copyWith(done: !item.done));
    final key = dayKey(item.date);
    final done = {...item.doneDates};
    done.contains(key) ? done.remove(key) : done.add(key);
    return save(item.copyWith(doneDates: done));
  }

  /// Removes a one-off item, or just this day of a weekly event.
  Future<void> removeDay(WeekItem item) {
    if (!item.weekly) return delete(item.id);
    return save(item.copyWith(skipDates: {...item.skipDates, dayKey(item.date)}));
  }

  /// Stops a weekly event from [day] on (earlier weeks keep their history).
  Future<void> stopFrom(WeekItem item, DateTime day) async {
    final last = dayOnly(day).subtract(const Duration(days: 1));
    if (last.isBefore(item.series.date)) return delete(item.id);
    return save(item.copyWith(until: last));
  }

  Future<void> delete(String id) async {
    await DatabaseHelper.instance.deleteWeekItem(id);
    await load();
  }
}

final weekProvider = StateNotifierProvider<WeekNotifier, WeekState>((ref) => WeekNotifier());

/// Set by the week widget ("tap a day") so the Tarefas screen opens the add sheet on that day.
final weekAddRequestProvider = StateProvider<DateTime?>((ref) => null);
