import 'package:flutter_test/flutter_test.dart';
import 'package:multisynk/models/fiorino_entry.dart';
import 'package:multisynk/providers/fiorino_provider.dart';
import 'package:multisynk/screens/fiorino_screen.dart' show nextPayoutDay;

import '../support/test_db.dart';

FiorinoEntry day(String id, double amount, DateTime date, {double pending = 0, DateTime? receivedAt}) => FiorinoEntry(
      id: id,
      amount: amount,
      date: date,
      safetyPercent: 0.10,
      maintenancePercent: 0.10,
      fuelPercent: 0.20,
      pendingAmount: pending,
      pendingSource: pending > 0 ? 'Lalamove' : null,
      availableOn: pending > 0 ? nextPayoutDay(date) : null,
      receivedAt: receivedAt,
    );

void main() {
  test('R\$ 500 no dia com R\$ 270 na Lalamove: entrou 230, a receber 270', () {
    final e = day('a', 500, DateTime(2026, 11, 27), pending: 270);
    expect(e.receivedOnDay, 230);
    expect(e.isPendingOpen, isTrue);
    expect(e.receivedFraction, closeTo(0.46, 1e-9));
    final sacado = e.copyWith(receivedAt: DateTime(2026, 12, 1));
    expect(sacado.isPendingOpen, isFalse);
    expect(sacado.receivedFraction, 1);
  });

  test('saque é na segunda-feira da semana seguinte', () {
    expect(nextPayoutDay(DateTime(2026, 11, 27)), DateTime(2026, 11, 30)); // sexta → segunda
    expect(nextPayoutDay(DateTime(2026, 11, 30)), DateTime(2026, 12, 7)); // segunda → próxima segunda
    expect(nextPayoutDay(DateTime(2026, 11, 29, 18)), DateTime(2026, 11, 30)); // domingo → amanhã
  });

  test('"posso gastar" só conta o que já entrou; o sacado entra no mês do saque', () {
    final now = DateTime.now();
    final thisMonth = DateTime(now.year, now.month, 1);
    final lastMonth = DateTime(now.year, now.month - 1, 25);
    final s = FiorinoState(entries: [
      day('a', 500, thisMonth, pending: 270), // entrou 230 neste mês, 270 aberto
      day('b', 300, lastMonth, pending: 300, receivedAt: thisMonth), // trabalhado mês passado, sacado agora
      day('c', 200, thisMonth), // tudo no dia
    ]);
    // parte livre = 60% (100 − 10 − 10 − 20)
    expect(s.monthAvailableReceived, closeTo((230 + 300 + 200) * 0.6, 1e-9));
    expect(s.monthAvailable, closeTo((500 + 200) * 0.6, 1e-9), reason: 'ganho do mês continua pelo dia trabalhado');
    expect(s.pendingTotal, 270);
    expect(s.openPending.single.id, 'a');
  });

  test('a prazo e saque persistem no banco e voltam da nuvem', () async {
    final h = newTestDb('fiorino_pending', TestClock());
    final e = day('x', 500, DateTime(2026, 11, 27), pending: 270);
    await h.insertFiorinoEntry(e);
    var got = (await h.getFiorinoEntries()).single;
    expect(got.toMap(), e.toMap());
    await h.insertFiorinoEntry(got.copyWith(receivedAt: DateTime(2026, 11, 30, 9)));
    got = (await h.getFiorinoEntries()).single;
    expect(got.receivedAt, DateTime(2026, 11, 30, 9));
    expect(FiorinoEntry.fromMap({...got.toMap(), 'pending_amount': 270}).pendingAmount, 270.0);
    expect(FiorinoEntry.fromMap(const {'id': 'old', 'amount': 100, 'date': '2026-11-01T00:00:00.000'}).pendingAmount, 0);
    await h.close();
  });
}
