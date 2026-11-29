import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../database/database_helper.dart';
import '../models/week_item.dart';
import '../services/widget_service.dart';
import '../services/notification_service.dart';

class WeekState {
  final List<WeekItem> items;
  const WeekState({this.items = const []});

  List<WeekItem> on(DateTime day) {
    final d = dayOnly(day);
    return items.where((i) => i.date == d).toList()
      ..sort((a, b) {
        if (a.done != b.done) return a.done ? 1 : -1;
        return (a.time ?? '99:99').compareTo(b.time ?? '99:99');
      });
  }

  /// Items of the week starting on [monday].
  List<WeekItem> week(DateTime monday) {
    final end = monday.add(const Duration(days: 7));
    return items.where((i) => !i.date.isBefore(monday) && i.date.isBefore(end)).toList();
  }

  /// Open items scheduled after the week starting on [monday].
  List<WeekItem> after(DateTime monday) {
    final end = monday.add(const Duration(days: 7));
    return items.where((i) => !i.date.isBefore(end) && !i.done).toList()..sort((a, b) => a.date.compareTo(b.date));
  }
}

class WeekNotifier extends StateNotifier<WeekState> {
  WeekNotifier() : super(const WeekState()) {
    load();
  }

  Future<void> load() async {
    final items = await DatabaseHelper.instance.getWeekItems();
    if (!mounted) return;
    state = WeekState(items: items);
    await WidgetService.updateWeek(items);
    await NotificationService.syncWeekReminders(items);
  }

  Future<void> add({required String title, required DateTime date, WeekKind kind = WeekKind.tarefa, String? time, String? notes}) async {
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
    ));
    await load();
  }

  Future<void> save(WeekItem item) async {
    await DatabaseHelper.instance.saveWeekItem(item);
    await load();
  }

  Future<void> toggle(WeekItem item) => save(item.copyWith(done: !item.done));

  Future<void> delete(String id) async {
    await DatabaseHelper.instance.deleteWeekItem(id);
    await load();
  }
}

final weekProvider = StateNotifierProvider<WeekNotifier, WeekState>((ref) => WeekNotifier());

/// Set by the week widget ("tap a day") so the Tarefas screen opens the add sheet on that day.
final weekAddRequestProvider = StateProvider<DateTime?>((ref) => null);
