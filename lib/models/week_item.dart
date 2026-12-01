import 'map_utils.dart';

/// Something for a given day of the week: a task, an appointment or something to buy.
enum WeekKind { tarefa, compromisso, compra }

extension WeekKindX on WeekKind {
  String get label => switch (this) {
        WeekKind.tarefa => 'Tarefa',
        WeekKind.compromisso => 'Compromisso',
        WeekKind.compra => 'Comprar',
      };

  /// Short label for tight controls.
  String get short => switch (this) {
        WeekKind.tarefa => 'Tarefa',
        WeekKind.compromisso => 'Agenda',
        WeekKind.compra => 'Comprar',
      };

  static WeekKind parse(String? v) => WeekKind.values.firstWhere((k) => k.name == v, orElse: () => WeekKind.tarefa);
}

DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Monday of the week that contains [d].
DateTime weekStart(DateTime d) => dayOnly(d).subtract(Duration(days: d.weekday - DateTime.monday));

class WeekItem {
  final String id;
  final DateTime date; // day only
  final String title;
  final WeekKind kind;
  final String? time; // "HH:mm"
  final String? notes;
  final bool done;
  final String? createdBy; // quem anotou (igor / regina)
  final DateTime createdAt;

  /// Fixed weekly event: repeats every week on [date]'s weekday, from [date] on.
  final bool weekly;

  /// Last day of a weekly series (null = forever).
  final DateTime? until;

  /// Days (yyyy-MM-dd) of a weekly series already done / removed just for that day.
  final Set<String> doneDates;
  final Set<String> skipDates;

  const WeekItem({
    required this.id,
    required this.date,
    required this.title,
    this.kind = WeekKind.tarefa,
    this.time,
    this.notes,
    this.done = false,
    this.createdBy,
    required this.createdAt,
    this.weekly = false,
    this.until,
    this.doneDates = const {},
    this.skipDates = const {},
    this.seriesStart,
  });

  /// Whether this (one-off or weekly) item happens on [day].
  bool occursOn(DateTime day) {
    final d = dayOnly(day);
    if (!weekly) return d == date;
    if (d.isBefore(date) || d.weekday != date.weekday) return false;
    if (until != null && d.isAfter(until!)) return false;
    return !skipDates.contains(dayKey(d));
  }

  /// The item as it happens on [day] (for weekly events: that day's copy, with that day's
  /// done state). Its [date] is the occurrence day; [seriesStart] keeps the series start.
  WeekItem occurrence(DateTime day) {
    if (!weekly) return this;
    final d = dayOnly(day);
    return WeekItem(
      id: id,
      date: d,
      title: title,
      kind: kind,
      time: time,
      notes: notes,
      done: doneDates.contains(dayKey(d)),
      createdBy: createdBy,
      createdAt: createdAt,
      weekly: true,
      until: until,
      doneDates: doneDates,
      skipDates: skipDates,
      seriesStart: date,
    );
  }

  WeekItem copyWith({
    DateTime? date,
    String? title,
    WeekKind? kind,
    String? time,
    bool clearTime = false,
    String? notes,
    bool? done,
    bool? weekly,
    DateTime? until,
    bool clearUntil = false,
    Set<String>? doneDates,
    Set<String>? skipDates,
  }) =>
      WeekItem(
        id: id,
        date: date ?? this.date,
        title: title ?? this.title,
        kind: kind ?? this.kind,
        time: clearTime ? null : (time ?? this.time),
        notes: notes ?? this.notes,
        done: done ?? this.done,
        createdBy: createdBy,
        createdAt: createdAt,
        weekly: weekly ?? this.weekly,
        until: clearUntil ? null : (until ?? this.until),
        doneDates: doneDates ?? this.doneDates,
        skipDates: skipDates ?? this.skipDates,
        seriesStart: seriesStart,
      );

  /// For an occurrence of a weekly event: the series' first day (else null).
  final DateTime? seriesStart;

  /// The stored series behind an occurrence (date back to the series start).
  WeekItem get series => seriesStart == null ? this : WeekItem(
        id: id,
        date: seriesStart!,
        title: title,
        kind: kind,
        time: time,
        notes: notes,
        createdBy: createdBy,
        createdAt: createdAt,
        weekly: weekly,
        until: until,
        doneDates: doneDates,
        skipDates: skipDates,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'date': dayKey(date),
        'title': title,
        'kind': kind.name,
        'time': time,
        'notes': notes,
        'done': done ? 1 : 0,
        'created_by': createdBy,
        'created_at': createdAt.toIso8601String(),
        'weekly': weekly ? 1 : 0,
        'until': until == null ? null : dayKey(until!),
        'done_dates': doneDates.isEmpty ? null : (doneDates.toList()..sort()).join(','),
        'skip_dates': skipDates.isEmpty ? null : (skipDates.toList()..sort()).join(','),
      };

  static Set<String> _set(Object? v) =>
      v == null || '$v'.isEmpty ? const {} : '$v'.split(',').where((x) => x.isNotEmpty).toSet();

  factory WeekItem.fromMap(Map<String, dynamic> m) => WeekItem(
        id: m['id'] as String,
        date: dayOnly(DateTime.parse(m['date'] as String)),
        title: m['title'] as String,
        kind: WeekKindX.parse(m['kind'] as String?),
        time: m['time'] as String?,
        notes: m['notes'] as String?,
        done: asBool(m['done']),
        createdBy: m['created_by'] as String?,
        createdAt: DateTime.parse(m['created_at'] as String),
        weekly: asBool(m['weekly']),
        until: m['until'] == null ? null : dayOnly(DateTime.parse(m['until'] as String)),
        doneDates: _set(m['done_dates']),
        skipDates: _set(m['skip_dates']),
      );
}

/// Money moved to the savings box ("caixinha").
class SavingsTransfer {
  final String id;
  final DateTime date;
  final double amount;
  final String? note;

  const SavingsTransfer({required this.id, required this.date, required this.amount, this.note});

  Map<String, dynamic> toMap() => {'id': id, 'date': date.toIso8601String(), 'amount': amount, 'note': note};

  factory SavingsTransfer.fromMap(Map<String, dynamic> m) => SavingsTransfer(
        id: m['id'] as String,
        date: DateTime.parse(m['date'] as String),
        amount: asDouble(m['amount']),
        note: m['note'] as String?,
      );
}
