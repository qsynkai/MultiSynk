import '../models/fiorino_entry.dart';

/// Custo de combustível estimado de um dia, a partir dos km rodados:
/// km ÷ consumo (km/L) × preço do litro. Null quando o dia não tem km.
double? dayFuelCost(FiorinoEntry e, FiorinoConfig c) {
  final km = e.km;
  if (km == null || km <= 0 || c.kmPerLiter <= 0) return null;
  return km / c.kmPerLiter * c.fuelPrice;
}

/// Controle de combustível de um dia.
class FuelDay {
  final FiorinoEntry entry;
  final double km;
  final double cost; // estimado pelos km
  final double liters;

  const FuelDay(this.entry, this.km, this.cost, this.liters);

  /// Quanto sobrou do ganho do dia depois do combustível.
  double get netAfterFuel => entry.amount - cost;

  /// Combustível como fatia do ganho do dia (0–1+).
  double get shareOfEarnings => entry.amount > 0 ? cost / entry.amount : 0;

  /// Ganho por km rodado.
  double get earnedPerKm => km > 0 ? entry.amount / km : 0;

  /// Cofrinho de combustível do dia menos o gasto estimado (negativo = faltou).
  double get potBalance => entry.toFuel - cost;
}

FuelDay? fuelDay(FiorinoEntry e, FiorinoConfig c) {
  final cost = dayFuelCost(e, c);
  if (cost == null) return null;
  return FuelDay(e, e.km!, cost, e.km! / c.kmPerLiter);
}

/// Resumo de combustível de um período (semana ou mês).
class FuelSummary {
  final List<FuelDay> days; // só dias com km
  final int entriesWithoutKm;
  final double fuelPot; // cofrinho de combustível do período inteiro
  final double realSpent; // abastecimentos registrados
  final double fuelPrice;

  const FuelSummary({
    required this.days,
    required this.entriesWithoutKm,
    required this.fuelPot,
    required this.realSpent,
    required this.fuelPrice,
  });

  bool get hasData => days.isNotEmpty;
  double get km => days.fold(0.0, (s, d) => s + d.km);
  double get cost => days.fold(0.0, (s, d) => s + d.cost);
  double get liters => days.fold(0.0, (s, d) => s + d.liters);
  double get earnedOnKmDays => days.fold(0.0, (s, d) => s + d.entry.amount);
  double get avgKmPerDay => days.isEmpty ? 0 : km / days.length;
  double get avgCostPerDay => days.isEmpty ? 0 : cost / days.length;
  double get costPerKm => km > 0 ? cost / km : 0;
  double get netAfterFuel => earnedOnKmDays - cost;

  /// Cofrinho de combustível menos o gasto estimado (negativo = o % do cofrinho não cobre).
  double get potBalance => fuelPot - cost;

  /// Consumo real aproximado: km ÷ litros comprados (precisa de abastecimentos registrados).
  double? get realKmPerLiter {
    if (realSpent <= 0 || fuelPrice <= 0 || km <= 0) return null;
    return km / (realSpent / fuelPrice);
  }

  /// Dia com maior gasto de combustível.
  FuelDay? get mostExpensiveDay =>
      days.isEmpty ? null : days.reduce((a, b) => b.cost > a.cost ? b : a);
}

FuelSummary fuelSummary(List<FiorinoEntry> entries, FiorinoConfig c) {
  final days = <FuelDay>[];
  var withoutKm = 0;
  for (final e in entries) {
    final d = fuelDay(e, c);
    if (d == null) {
      withoutKm++;
    } else {
      days.add(d);
    }
  }
  days.sort((a, b) => b.entry.date.compareTo(a.entry.date));
  return FuelSummary(
    days: days,
    entriesWithoutKm: withoutKm,
    fuelPot: entries.fold(0.0, (s, e) => s + e.toFuel),
    realSpent: entries.fold(0.0, (s, e) => s + (e.fuelSpent ?? 0)),
    fuelPrice: c.fuelPrice,
  );
}
