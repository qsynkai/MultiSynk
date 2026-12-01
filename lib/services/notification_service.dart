import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../models/week_item.dart';

/// Reminder slots of a day: every 2 hours from 08:00 to 20:00.
const reminderHours = [8, 10, 12, 14, 16, 18, 20];

/// One scheduled reminder.
class Reminder {
  final DateTime at;
  final String title;
  final String body;
  const Reminder(this.at, this.title, this.body);
}

String _label(WeekItem i) => '${i.time != null ? '${i.time} ' : ''}${i.title}';

/// Reminders for the open items in [occurrences] (any kind: tarefa, compromisso, compra):
/// - every 2 hours on the item's day (08:00–20:00), one notification per slot listing
///   everything still open that day;
/// - 1 hour before each item that has a time.
/// Only moments still ahead of [now]. Marking an item done removes it on the next sync.
List<Reminder> buildReminders(List<WeekItem> occurrences, DateTime now) {
  final byDay = <DateTime, List<WeekItem>>{};
  for (final i in occurrences) {
    if (i.done) continue;
    byDay.putIfAbsent(dayOnly(i.date), () => []).add(i);
  }
  final out = <Reminder>[];
  final today = dayOnly(now);
  for (final entry in byDay.entries) {
    final day = entry.key;
    final open = entry.value..sort((a, b) => (a.time ?? '99:99').compareTo(b.time ?? '99:99'));
    final when = day == today ? 'hoje' : (day == today.add(const Duration(days: 1)) ? 'amanhã' : null);
    for (final h in reminderHours) {
      final at = day.add(Duration(hours: h));
      if (!at.isAfter(now)) continue;
      final title = open.length == 1
          ? '${_kindWord(open.first.kind)}${when != null ? ' $when' : ''}: ${_label(open.first)}'
          : '${open.length} pendentes${when != null ? ' $when' : ''}';
      final body = open.length == 1
          ? 'Toque para abrir. O lembrete para quando marcar como feito.'
          : open.map(_label).join(' · ');
      out.add(Reminder(at, title, body));
    }
    for (final i in open) {
      final t = i.time?.split(':');
      if (t == null || t.length != 2) continue;
      final at = day.add(Duration(hours: int.tryParse(t[0]) ?? 0, minutes: int.tryParse(t[1]) ?? 0)).subtract(const Duration(hours: 1));
      if (at.isAfter(now) && dayOnly(at) == day) {
        out.add(Reminder(at, 'Daqui a 1 hora: ${i.title}', '${_kindWord(i.kind)} às ${i.time}'));
      }
    }
  }
  return out..sort((a, b) => a.at.compareTo(b.at));
}

String _kindWord(WeekKind k) => switch (k) {
      WeekKind.compromisso => 'Compromisso',
      WeekKind.compra => 'Comprar',
      WeekKind.tarefa => 'Tarefa',
    };

/// Local reminders of the weekly planner. Rescheduled from scratch whenever the planner
/// changes, so marking something done stops its reminders.
class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static Future<void>? _initializing;
  static List<WeekItem> _last = const [];

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'lembretes_semana',
      'Lembretes da semana',
      channelDescription: 'Compromissos, tarefas e compras do dia até marcar como feito',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  static bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Reminders only exist on the Android app (not on the website).
  static bool get supported => _android;

  static AndroidFlutterLocalNotificationsPlugin? get _androidImpl =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  /// Sets up the plugin. Never asks for permission here: at startup there is no screen yet,
  /// and a permission dialog there could stall the app. See [requestPermission].
  static Future<void> init() {
    if (!_android) return Future.value();
    return _initializing ??= () async {
      tzdata.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('America/Sao_Paulo'));
      await _plugin.initialize(const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));
      _ready = true;
    }();
  }

  /// Asks for the notification permission (Android 13+) once the app is on screen, then
  /// schedules again with what is known.
  static Future<bool> requestPermission() async {
    if (!_android) return false;
    await init();
    final granted = await _androidImpl?.requestNotificationsPermission() ?? false;
    await syncWeekReminders(_last);
    return granted;
  }

  static Future<bool> enabled() async {
    if (!_android) return false;
    await init();
    return await _androidImpl?.areNotificationsEnabled() ?? false;
  }

  /// Immediate notification + one in 1 minute, to check the phone really delivers them.
  static Future<void> test() async {
    if (!_android) return;
    await init();
    await _plugin.show(9000, 'Lembretes ativos ✓', 'Assim chegam os avisos da semana.', _details);
    await _plugin.zonedSchedule(
      9001,
      'Teste agendado ✓',
      'Os lembretes de 2 em 2 horas vão chegar assim.',
      tz.TZDateTime.now(tz.local).add(const Duration(minutes: 1)),
      _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  static Future<void> syncWeekReminders(List<WeekItem> occurrences) async {
    _last = occurrences;
    if (!_android) return;
    try {
      await init();
      if (!_ready) return;
      final now = DateTime.now();
      final horizon = dayOnly(now).add(const Duration(days: 15));
      final reminders = buildReminders(occurrences.where((i) => i.date.isBefore(horizon)).toList(), now);
      // Only our own ids (0..399); 9000+ are the test notifications.
      for (final p in await _plugin.pendingNotificationRequests()) {
        if (p.id < 400) await _plugin.cancel(p.id);
      }
      for (var id = 0; id < reminders.length && id < 400; id++) {
        final r = reminders[id];
        await _plugin.zonedSchedule(
          id,
          r.title,
          r.body,
          tz.TZDateTime.from(r.at, tz.local),
          _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        );
      }
    } catch (e) {
      debugPrint('[Lembretes] $e');
    }
  }
}
