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

  /// Parte do ganho que ficou a prazo (ex.: saldo Lalamove para sacar depois). 0 = recebeu tudo no dia.
  final double pendingAmount;

  /// De onde vem o valor a prazo (ex.: 'Lalamove').
  final String? pendingSource;

  /// Quando o valor a prazo libera para saque.
  final DateTime? availableOn;

  /// Quando o valor a prazo foi sacado (null = ainda a receber).
  final DateTime? receivedAt;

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
    this.pendingAmount = 0,
    this.pendingSource,
    this.availableOn,
    this.receivedAt,
  });

  bool get hasPending => pendingAmount > 0;
  bool get isPendingOpen => hasPending && receivedAt == null;

  /// Dinheiro que entrou no próprio dia.
  double get receivedOnDay => (amount - pendingAmount).clamp(0, amount).toDouble();

  /// Fração do ganho que já está no bolso.
  double get receivedFraction {
    if (amount <= 0) return 0;
    final got = receivedOnDay + (receivedAt != null ? pendingAmount.clamp(0, amount) : 0);
    return (got / amount).clamp(0.0, 1.0);
  }

  FiorinoEntry copyWith({
    double? amount,
    DateTime? date,
    String? notes,
    bool clearNotes = false,
    double? km,
    bool clearKm = false,
    double? fuelSpent,
    bool clearFuelSpent = false,
    double? pendingAmount,
    String? pendingSource,
    DateTime? availableOn,
    DateTime? receivedAt,
    bool clearReceivedAt = false,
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
    pendingAmount: pendingAmount ?? this.pendingAmount,
    pendingSource: pendingSource ?? this.pendingSource,
    availableOn: availableOn ?? this.availableOn,
    receivedAt: clearReceivedAt ? null : (receivedAt ?? this.receivedAt),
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
    'pending_amount': pendingAmount,
    'pending_source': pendingSource,
    'available_on': availableOn?.toIso8601String(),
    'received_at': receivedAt?.toIso8601String(),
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
    pendingAmount: asDouble(map['pending_amount']),
    pendingSource: map['pending_source'] as String?,
    availableOn: map['available_on'] == null ? null : DateTime.parse(map['available_on'] as String),
    receivedAt: map['received_at'] == null ? null : DateTime.parse(map['received_at'] as String),
  );
}
