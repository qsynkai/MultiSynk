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
  });

  WeekItem copyWith({DateTime? date, String? title, WeekKind? kind, String? time, bool clearTime = false, String? notes, bool? done}) =>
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
      };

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
