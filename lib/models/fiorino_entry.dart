import 'map_utils.dart';

class FiorinoConfig {
  final double safetyPercent;
  final double maintenancePercent;
  final double fuelPercent;

  /// Consumo médio da Fiorino (km por litro) e preço do litro — base do
  /// custo de combustível estimado a partir dos km rodados no dia.
  final double kmPerLiter;
  final double fuelPrice;

  const FiorinoConfig({
    this.safetyPercent = 0.10,
    this.maintenancePercent = 0.10,
    this.fuelPercent = 0.20,
    this.kmPerLiter = 10.0,
    this.fuelPrice = 6.20,
  });

  double get availablePercent =>
      (1.0 - safetyPercent - maintenancePercent - fuelPercent).clamp(0.0, 1.0);

  Map<String, dynamic> toMap() => {
    'key': 'fiorino_config',
    'safety_percent': safetyPercent,
    'maintenance_percent': maintenancePercent,
    'fuel_percent': fuelPercent,
    'km_per_liter': kmPerLiter,
    'fuel_price': fuelPrice,
  };

  factory FiorinoConfig.fromMap(Map<String, dynamic> map) => FiorinoConfig(
    safetyPercent: asDouble(map['safety_percent'], 0.10),
    maintenancePercent: asDouble(map['maintenance_percent'], 0.10),
    fuelPercent: asDouble(map['fuel_percent'], 0.20),
    kmPerLiter: asDouble(map['km_per_liter'], 10.0),
    fuelPrice: asDouble(map['fuel_price'], 6.20),
  );

  FiorinoConfig copyWith({
    double? safetyPercent,
    double? maintenancePercent,
    double? fuelPercent,
    double? kmPerLiter,
    double? fuelPrice,
  }) => FiorinoConfig(
    safetyPercent: safetyPercent ?? this.safetyPercent,
    maintenancePercent: maintenancePercent ?? this.maintenancePercent,
    fuelPercent: fuelPercent ?? this.fuelPercent,
    kmPerLiter: kmPerLiter ?? this.kmPerLiter,
    fuelPrice: fuelPrice ?? this.fuelPrice,
  );
}

class FiorinoEntry {
  final String id;
  final double amount;
  final DateTime date;
  final String? notes;
  final double safetyPercent;
  final double maintenancePercent;
  final double fuelPercent;

  /// Km rodados no dia (null = não informado).
  final double? km;

  /// Quanto foi abastecido no dia, em R$ (null = não abasteceu / não informado).
  final double? fuelSpent;

  const FiorinoEntry({
    required this.id,
    required this.amount,
    required this.date,
    this.notes,
    required this.safetyPercent,
    required this.maintenancePercent,
    this.fuelPercent = 0.20,
    this.km,
    this.fuelSpent,
  });

  FiorinoEntry copyWith({
    double? amount,
    DateTime? date,
    String? notes,
    bool clearNotes = false,
    double? km,
    bool clearKm = false,
    double? fuelSpent,
    bool clearFuelSpent = false,
  }) => FiorinoEntry(
    id: id,
    amount: amount ?? this.amount,
    date: date ?? this.date,
    notes: clearNotes ? null : (notes ?? this.notes),
    safetyPercent: safetyPercent,
    maintenancePercent: maintenancePercent,
    fuelPercent: fuelPercent,
    km: clearKm ? null : (km ?? this.km),
    fuelSpent: clearFuelSpent ? null : (fuelSpent ?? this.fuelSpent),
  );

  double get toSafety => amount * safetyPercent;
  double get toMaintenance => amount * maintenancePercent;
  double get toFuel => amount * fuelPercent;
  double get available =>
      amount * (1.0 - safetyPercent - maintenancePercent - fuelPercent).clamp(0.0, 1.0);

  Map<String, dynamic> toMap() => {
    'id': id,
    'amount': amount,
    'date': date.toIso8601String(),
    'notes': notes,
    'safety_percent': safetyPercent,
    'maintenance_percent': maintenancePercent,
    'fuel_percent': fuelPercent,
    'km': km,
    'fuel_spent': fuelSpent,
  };

  factory FiorinoEntry.fromMap(Map<String, dynamic> map) => FiorinoEntry(
    id: map['id'] as String,
    amount: asDouble(map['amount']),
    date: DateTime.parse(map['date'] as String),
    notes: map['notes'] as String?,
    safetyPercent: asDouble(map['safety_percent'], 0.10),
    maintenancePercent: asDouble(map['maintenance_percent'], 0.10),
    fuelPercent: asDouble(map['fuel_percent'], 0.20),
    km: map['km'] == null ? null : asDouble(map['km']),
    fuelSpent: map['fuel_spent'] == null ? null : asDouble(map['fuel_spent']),
  );
}
