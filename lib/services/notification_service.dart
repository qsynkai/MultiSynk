import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../models/week_item.dart';

/// When to remind about an open appointment on its day: every 2 hours from 08:00 to 20:00,
/// plus 1 hour before its time (if it has one). Only moments still ahead of [now].
List<DateTime> reminderTimes(WeekItem item, DateTime now) {
  if (item.done || item.kind != WeekKind.compromisso) return const [];
  final day = dayOnly(item.date);
  final times = <DateTime>{
    for (var h = 8; h <= 20; h += 2) day.add(Duration(hours: h)),
  };
  final t = item.time?.split(':');
  if (t != null && t.length == 2) {
    final at = day.add(Duration(hours: int.tryParse(t[0]) ?? 0, minutes: int.tryParse(t[1]) ?? 0));
    final before = at.subtract(const Duration(hours: 1));
    if (before.day == day.day) times.add(before);
  }
  return (times.where((x) => x.isAfter(now)).toList()..sort());
}

/// Local reminders for appointments ("compromissos") of the weekly planner. Rescheduled
/// from scratch whenever the planner changes, so marking one as done stops its reminders.
class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static const _channel = AndroidNotificationDetails(
    'compromissos',
    'Compromissos',
    channelDescription: 'Lembretes dos compromissos da semana até marcar como feito',
    importance: Importance.high,
    priority: Priority.high,
  );

  static Future<void> init() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('America/Sao_Paulo'));
    await _plugin.initialize(const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    _ready = true;
  }

  static Future<void> syncWeekReminders(List<WeekItem> items) async {
    if (!_ready) return;
    try {
      await _plugin.cancelAll();
      final now = DateTime.now();
      final horizon = dayOnly(now).add(const Duration(days: 15));
      var id = 0;
      final open = items.where((i) => i.kind == WeekKind.compromisso && !i.done && i.date.isBefore(horizon)).toList()
        ..sort((a, b) => a.date.compareTo(b.date));
      for (final item in open) {
        for (final at in reminderTimes(item, now)) {
          if (id >= 400) return; // Android keeps at most 500 alarms per app
          final when = item.time != null ? ' às ${item.time}' : '';
          final isToday = dayOnly(at) == dayOnly(now);
          await _plugin.zonedSchedule(
            id++,
            'Compromisso${isToday ? ' hoje' : ''}: ${item.title}$when',
            'Toque para abrir. O lembrete para quando você marcar como feito.',
            tz.TZDateTime.from(at, tz.local),
            const NotificationDetails(android: _channel),
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
          );
        }
      }
    } catch (e) {
      debugPrint('[Lembretes] $e');
    }
  }
}
