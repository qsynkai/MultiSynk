import 'package:flutter_test/flutter_test.dart';
import 'package:multisynk/logic/launch_days.dart';
import 'package:multisynk/models/fiorino_entry.dart';
import 'package:multisynk/models/transaction.dart';
import 'package:multisynk/models/week_item.dart';
import 'package:multisynk/providers/savings_provider.dart' show transferredIn;
import 'package:multisynk/providers/week_provider.dart';
import 'package:multisynk/services/notification_service.dart' show buildReminders;

import '../support/test_db.dart';

WeekItem item(String id, DateTime date, {String? time, bool done = false}) =>
    WeekItem(id: id, date: date, title: id, time: time, done: done, createdAt: DateTime(2026, 11, 1));

void main() {
  test('semana começa na segunda', () {
    expect(weekStart(DateTime(2026, 11, 29, 20)), DateTime(2026, 11, 23)); // domingo → segunda anterior
    expect(weekStart(DateTime(2026, 11, 30)), DateTime(2026, 11, 30));
    expect(dayKey(DateTime(2026, 12, 7)), '2026-12-07');
  });

  test('dias com lançamento ignoram o automático; sequência termina hoje ou ontem', () {
    final days = launchDays(
      transactions: [
        Transaction(id: 'a', description: 'Mercado', amount: 50, type: TransactionType.expense, date: DateTime(2026, 11, 26, 18)),
        Transaction(id: 'fe-rent-2026-11', description: 'Aluguel', amount: 1500, type: TransactionType.expense, date: DateTime(2026, 11, 25)),
      ],
      fiorino: [
        FiorinoEntry(id: 'f', amount: 300, date: DateTime(2026, 11, 27), safetyPercent: 0.1, maintenancePercent: 0.1),
        FiorinoEntry(id: 'g', amount: 300, date: DateTime(2026, 11, 28), safetyPercent: 0.1, maintenancePercent: 0.1),
      ],
    );
    expect(days, {DateTime(2026, 11, 26), DateTime(2026, 11, 27), DateTime(2026, 11, 28)});
    expect(launchStreak(days, DateTime(2026, 11, 29, 9)), 3, reason: 'hoje ainda aberto conta até ontem');
    expect(launchStreak(days, DateTime(2026, 11, 30)), 0);
  });

  test('itens do dia: pendentes primeiro, por horário; semana e mais adiante', () {
    final s = WeekState(items: [
      item('tarde', DateTime(2026, 11, 30), time: '15:00'),
      item('feito', DateTime(2026, 11, 30), time: '08:00', done: true),
      item('cedo', DateTime(2026, 11, 30), time: '09:00'),
      item('sem-hora', DateTime(2026, 11, 30)),
      item('daqui-2-semanas', DateTime(2026, 12, 14)),
    ]);
    expect(s.on(DateTime(2026, 11, 30, 22)).map((i) => i.id), ['cedo', 'tarde', 'sem-hora', 'feito']);
    expect(s.week(DateTime(2026, 11, 30)).length, 4);
    expect(s.after(DateTime(2026, 11, 30)).single.id, 'daqui-2-semanas');
  });

  test('itens da semana e transferências da caixinha persistem', () async {
    final h = newTestDb('week', TestClock());
    final it = WeekItem(
      id: 'w', date: DateTime(2026, 12, 14), title: 'Dentista', kind: WeekKind.compromisso, time: '14:30',
      createdBy: 'regina', createdAt: DateTime(2026, 11, 29, 10),
    );
    await h.saveWeekItem(it);
    expect((await h.getWeekItems()).single.toMap(), it.toMap());
    await h.saveWeekItem(it.copyWith(done: true, clearTime: true));
    final got = (await h.getWeekItems()).single;
    expect(got.done, isTrue);
    expect(got.time, isNull);

    await h.saveSavingsTransfer(SavingsTransfer(id: 't1', date: DateTime(2026, 11, 28), amount: 300));
    await h.saveSavingsTransfer(SavingsTransfer(id: 't2', date: DateTime(2026, 10, 28), amount: 200));
    final list = await h.getSavingsTransfers();
    expect(transferredIn(list, DateTime(2026, 11)), 300);
    await h.close();
  });

  test('lembretes: todos os tipos, 1 aviso por horário (8h–20h) com o que falta + 1h antes', () {
    final c = WeekItem(id: 'c', date: DateTime(2026, 12, 1), title: 'Dentista', kind: WeekKind.compromisso, time: '14:30', createdAt: DateTime(2026, 11, 1));
    final t = WeekItem(id: 't', date: DateTime(2026, 12, 1), title: 'Pagar boleto', createdAt: DateTime(2026, 11, 1));
    final feito = WeekItem(id: 'f', date: DateTime(2026, 12, 1), title: 'Feito', done: true, createdAt: DateTime(2026, 11, 1));
    final r = buildReminders([c, t, feito], DateTime(2026, 12, 1, 11, 0));
    expect(r.map((x) => '${x.at.hour}:${x.at.minute}'), ['12:0', '13:30', '14:0', '16:0', '18:0', '20:0']);
    expect(r.first.title, '2 pendentes hoje');
    expect(r.first.body, '14:30 Dentista · Pagar boleto');
    expect(r[1].title, 'Daqui a 1 hora: Dentista');

    final soTarefa = buildReminders([t], DateTime(2026, 11, 30, 21));
    expect(soTarefa.length, 7, reason: 'tarefa também gera lembrete, amanhã de 8h a 20h');
    expect(soTarefa.first.title, 'Tarefa amanhã: Pagar boleto');
    expect(buildReminders([feito], DateTime(2026, 12, 1, 7)), isEmpty);
  });

  test('evento semanal fixo: aparece toda semana, feito e "tirar só este dia" valem por dia', () {
    final academia = WeekItem(
      id: 'a', date: DateTime(2026, 12, 1), title: 'Academia', kind: WeekKind.compromisso, time: '19:00',
      weekly: true, createdAt: DateTime(2026, 11, 1),
    );
    expect(academia.occursOn(DateTime(2026, 12, 8)), isTrue); // terça seguinte
    expect(academia.occursOn(DateTime(2026, 11, 24)), isFalse, reason: 'antes de começar');
    expect(academia.occursOn(DateTime(2026, 12, 9)), isFalse, reason: 'outro dia da semana');

    final s = WeekState(items: [academia.copyWith(doneDates: {'2026-12-01'}, skipDates: {'2026-12-15'})]);
    expect(s.on(DateTime(2026, 12, 1)).single.done, isTrue);
    expect(s.on(DateTime(2026, 12, 8)).single.done, isFalse, reason: 'feito só naquela semana');
    expect(s.on(DateTime(2026, 12, 15)), isEmpty, reason: 'tirado só desse dia');
    expect(s.occurrences(DateTime(2026, 11, 30), 35).length, 4); // 1, 8, 22 e 29/12 (15 tirado)
    final occ = s.on(DateTime(2026, 12, 8)).single;
    expect(occ.series.date, DateTime(2026, 12, 1), reason: 'editar a ocorrência mexe na série');
    expect(s.after(DateTime(2026, 11, 30)), isEmpty, reason: 'fixos não poluem "mais adiante"');

    final parou = WeekState(items: [academia.copyWith(until: DateTime(2026, 12, 14))]);
    expect(parou.on(DateTime(2026, 12, 15)), isEmpty);
    expect(parou.on(DateTime(2026, 12, 8)).length, 1);

    // Lembretes saem para cada semana do evento fixo.
    final r = buildReminders(s.occurrences(DateTime(2026, 12, 7), 7), DateTime(2026, 12, 7, 9));
    expect(r.where((x) => x.at.day == 8).length, 8); // 7 horários + 1h antes
  });

  test('evento semanal persiste dias feitos e tirados', () async {
    final h = newTestDb('weekly', TestClock());
    final w = WeekItem(id: 'w', date: DateTime(2026, 12, 2), title: 'Feira', kind: WeekKind.compra, weekly: true,
        until: DateTime(2027, 3, 31), doneDates: {'2026-12-02'}, skipDates: {'2026-12-09'}, createdAt: DateTime(2026, 11, 1));
    await h.saveWeekItem(w);
    expect((await h.getWeekItems()).single.toMap(), w.toMap());
    await h.close();
  });
}
