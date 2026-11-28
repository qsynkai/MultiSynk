import 'package:flutter_test/flutter_test.dart';
import 'package:multisynk/logic/fiorino_fuel.dart';
import 'package:multisynk/models/fiorino_entry.dart';

import '../support/test_db.dart';

FiorinoEntry entry(String id, double amount, int day, {double? km, double? fuelSpent}) => FiorinoEntry(
      id: id,
      amount: amount,
      date: DateTime(2026, 11, day),
      safetyPercent: 0.10,
      maintenancePercent: 0.10,
      fuelPercent: 0.20,
      km: km,
      fuelSpent: fuelSpent,
    );

void main() {
  const config = FiorinoConfig(kmPerLiter: 10, fuelPrice: 6);

  group('dia', () {
    test('custo = km ÷ km/L × preço do litro', () {
      final d = fuelDay(entry('a', 300, 3, km: 120), config)!;
      expect(d.liters, closeTo(12, 1e-9));
      expect(d.cost, closeTo(72, 1e-9));
      expect(d.netAfterFuel, closeTo(228, 1e-9));
      expect(d.earnedPerKm, closeTo(2.5, 1e-9));
      expect(d.shareOfEarnings, closeTo(0.24, 1e-9));
      // cofrinho do dia: 20% de 300 = 60 → faltam 12
      expect(d.potBalance, closeTo(-12, 1e-9));
    });

    test('sem km (ou km zero / consumo inválido) não tem custo', () {
      expect(fuelDay(entry('a', 300, 3), config), isNull);
      expect(fuelDay(entry('a', 300, 3, km: 0), config), isNull);
      expect(fuelDay(entry('a', 300, 3, km: 50), const FiorinoConfig(kmPerLiter: 0)), isNull);
    });
  });

  group('período', () {
    test('soma só os dias com km e conta os que ficaram de fora', () {
      final s = fuelSummary([
        entry('a', 300, 3, km: 120),
        entry('b', 200, 4, km: 80, fuelSpent: 100),
        entry('c', 150, 5),
      ], config);
      expect(s.days.length, 2);
      expect(s.entriesWithoutKm, 1);
      expect(s.km, 200);
      expect(s.cost, closeTo(120, 1e-9));
      expect(s.avgKmPerDay, 100);
      expect(s.avgCostPerDay, closeTo(60, 1e-9));
      expect(s.costPerKm, closeTo(0.6, 1e-9));
      expect(s.earnedOnKmDays, 500);
      expect(s.netAfterFuel, closeTo(380, 1e-9));
      // cofrinho = 20% de todas as entradas (650) = 130 → sobra 10
      expect(s.fuelPot, closeTo(130, 1e-9));
      expect(s.potBalance, closeTo(10, 1e-9));
      expect(s.realSpent, 100);
      // 100 ÷ 6 = 16,67 L comprados → 200 km ÷ 16,67 L = 12 km/L
      expect(s.realKmPerLiter, closeTo(12, 1e-9));
      expect(s.mostExpensiveDay!.entry.id, 'a');
      expect(s.days.first.entry.id, 'b', reason: 'mais recente primeiro');
    });

    test('vazio', () {
      final s = fuelSummary(const [], config);
      expect(s.hasData, isFalse);
      expect(s.costPerKm, 0);
      expect(s.realKmPerLiter, isNull);
      expect(s.mostExpensiveDay, isNull);
    });
  });

  test('km e abastecimento persistem e podem ser editados/limpos no banco', () async {
    final h = newTestDb('fiorino_km', TestClock());
    final e = entry('x', 250, 10, km: 95.5, fuelSpent: 60);
    await h.insertFiorinoEntry(e);
    var got = (await h.getFiorinoEntries()).single;
    expect(got.km, 95.5);
    expect(got.fuelSpent, 60);

    await h.insertFiorinoEntry(got.copyWith(km: 110, clearFuelSpent: true));
    got = (await h.getFiorinoEntries()).single;
    expect(got.km, 110);
    expect(got.fuelSpent, isNull);
    expect(got.amount, 250);

    await h.saveFiorinoConfig(const FiorinoConfig(kmPerLiter: 11.5, fuelPrice: 5.89));
    final c = await h.getFiorinoConfig();
    expect(c.kmPerLiter, 11.5);
    expect(c.fuelPrice, 5.89);
    await h.close();
  });

  test('edição vinda da nuvem sem a coluna km (antes da migração) não apaga o km local', () async {
    final clock = TestClock(1000);
    final h = newTestDb('fiorino_km_pull', clock);
    await h.insertFiorinoEntry(entry('y', 200, 11, km: 80));
    final cloud = entry('y', 260, 11).toMap()
      ..remove('km')
      ..remove('fuel_spent')
      ..['updated_at'] = 5000
      ..['deleted'] = false
      ..['household_id'] = 'h1';
    expect(await h.applyRemoteRows('fiorino_entries', 'id', [cloud]), 1);
    final got = (await h.getFiorinoEntries()).single;
    expect(got.amount, 260, reason: 'remote edit applied');
    expect(got.km, 80, reason: 'local-only column kept');
    await h.close();
  });
}
