import 'map_utils.dart';

/// Loja (roupas e bijuterias) dentro do Studio.

const storeKinds = <String>['Roupa', 'Bijuteria', 'Acessório'];

/// How a sale was paid. Fees come from [StoreConfig].
enum StorePay { pix, dinheiro, debito, credito, fiado }

extension StorePayX on StorePay {
  String get label => switch (this) {
        StorePay.pix => 'Pix',
        StorePay.dinheiro => 'Dinheiro',
        StorePay.debito => 'Débito',
        StorePay.credito => 'Crédito',
        StorePay.fiado => 'Fiado',
      };

  static StorePay parse(String? v) =>
      StorePay.values.firstWhere((p) => p.name == v, orElse: () => StorePay.pix);
}

class StoreProduct {
  final String id;
  final String name;
  final String kind;
  final String? size;
  final String? color;
  final double cost; // quanto pagou por unidade
  final double price; // preço de venda
  final int stock;
  final String? notes;
  final DateTime createdAt;

  const StoreProduct({
    required this.id,
    required this.name,
    this.kind = 'Roupa',
    this.size,
    this.color,
    required this.cost,
    required this.price,
    this.stock = 0,
    this.notes,
    required this.createdAt,
  });

  double get profit => price - cost;
  double get margin => price > 0 ? profit / price : 0;
  double get stockValue => cost * stock;

  String get variant => [if (size != null && size!.isNotEmpty) size!, if (color != null && color!.isNotEmpty) color!].join(' · ');

  StoreProduct copyWith({
    String? name,
    String? kind,
    String? size,
    String? color,
    double? cost,
    double? price,
    int? stock,
    String? notes,
  }) =>
      StoreProduct(
        id: id,
        name: name ?? this.name,
        kind: kind ?? this.kind,
        size: size ?? this.size,
        color: color ?? this.color,
        cost: cost ?? this.cost,
        price: price ?? this.price,
        stock: stock ?? this.stock,
        notes: notes ?? this.notes,
        createdAt: createdAt,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'kind': kind,
        'size': size,
        'color': color,
        'cost': cost,
        'price': price,
        'stock': stock,
        'notes': notes,
        'created_at': createdAt.toIso8601String(),
      };

  factory StoreProduct.fromMap(Map<String, dynamic> m) => StoreProduct(
        id: m['id'] as String,
        name: m['name'] as String,
        kind: (m['kind'] as String?) ?? 'Roupa',
        size: m['size'] as String?,
        color: m['color'] as String?,
        cost: asDouble(m['cost']),
        price: asDouble(m['price']),
        stock: asInt(m['stock']),
        notes: m['notes'] as String?,
        createdAt: DateTime.parse(m['created_at'] as String),
      );
}

/// One line of a sale (a sale with several pieces shares [groupId]).
/// Cost and price are copied at sale time, so later price changes don't rewrite history.
class StoreSale {
  final String id;
  final String groupId;
  final DateTime date;
  final String? productId;
  final String name;
  final int quantity;
  final double unitPrice;
  final double unitCost;
  final double discount; // R$ off this line
  final StorePay pay;
  final int installments;
  final double feePercent; // maquininha
  final String? clientName;
  final bool fromAppointment; // cliente do atendimento
  final DateTime? paidAt; // null = fiado em aberto

  const StoreSale({
    required this.id,
    required this.groupId,
    required this.date,
    this.productId,
    required this.name,
    this.quantity = 1,
    required this.unitPrice,
    required this.unitCost,
    this.discount = 0,
    this.pay = StorePay.pix,
    this.installments = 1,
    this.feePercent = 0,
    this.clientName,
    this.fromAppointment = false,
    this.paidAt,
  });

  bool get isPaid => paidAt != null;
  double get gross => (unitPrice * quantity - discount).clamp(0, double.infinity).toDouble();
  double get fee => gross * feePercent;
  double get net => gross - fee;
  double get cost => unitCost * quantity;
  double get profit => net - cost;

  StoreSale copyWith({DateTime? paidAt}) => StoreSale(
        id: id,
        groupId: groupId,
        date: date,
        productId: productId,
        name: name,
        quantity: quantity,
        unitPrice: unitPrice,
        unitCost: unitCost,
        discount: discount,
        pay: pay,
        installments: installments,
        feePercent: feePercent,
        clientName: clientName,
        fromAppointment: fromAppointment,
        paidAt: paidAt ?? this.paidAt,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'group_id': groupId,
        'date': date.toIso8601String(),
        'product_id': productId,
        'name': name,
        'quantity': quantity,
        'unit_price': unitPrice,
        'unit_cost': unitCost,
        'discount': discount,
        'pay': pay.name,
        'installments': installments,
        'fee_percent': feePercent,
        'client_name': clientName,
        'from_appointment': fromAppointment ? 1 : 0,
        'paid_at': paidAt?.toIso8601String(),
      };

  factory StoreSale.fromMap(Map<String, dynamic> m) => StoreSale(
        id: m['id'] as String,
        groupId: (m['group_id'] as String?) ?? m['id'] as String,
        date: DateTime.parse(m['date'] as String),
        productId: m['product_id'] as String?,
        name: m['name'] as String,
        quantity: asInt(m['quantity'], 1),
        unitPrice: asDouble(m['unit_price']),
        unitCost: asDouble(m['unit_cost']),
        discount: asDouble(m['discount']),
        pay: StorePayX.parse(m['pay'] as String?),
        installments: asInt(m['installments'], 1),
        feePercent: asDouble(m['fee_percent']),
        clientName: m['client_name'] as String?,
        fromAppointment: asBool(m['from_appointment']),
        paidAt: m['paid_at'] == null ? null : DateTime.parse(m['paid_at'] as String),
      );
}

class StoreConfig {
  /// Preço sugerido = custo × markup.
  final double markup;

  /// Margem mínima aceitável (define o desconto máximo).
  final double minMargin;

  /// Taxas da maquininha.
  final double feeDebit;
  final double feeCredit; // à vista
  final double feeCreditInstallments; // parcelado

  /// Parte do lucro da loja que fica de reserva.
  final double reservePercent;

  /// Parte dos gastos "compartilhados" do Studio que a loja paga.
  final double sharedPercent;

  /// Arredonda preço sugerido para terminar em ,90.
  final bool roundTo90;

  const StoreConfig({
    this.markup = 2.2,
    this.minMargin = 0.30,
    this.feeDebit = 0.0199,
    this.feeCredit = 0.0499,
    this.feeCreditInstallments = 0.0899,
    this.reservePercent = 0.10,
    this.sharedPercent = 0.0,
    this.roundTo90 = true,
  });

  double feeFor(StorePay pay, int installments) => switch (pay) {
        StorePay.debito => feeDebit,
        StorePay.credito => installments > 1 ? feeCreditInstallments : feeCredit,
        _ => 0,
      };

  StoreConfig copyWith({
    double? markup,
    double? minMargin,
    double? feeDebit,
    double? feeCredit,
    double? feeCreditInstallments,
    double? reservePercent,
    double? sharedPercent,
    bool? roundTo90,
  }) =>
      StoreConfig(
        markup: markup ?? this.markup,
        minMargin: minMargin ?? this.minMargin,
        feeDebit: feeDebit ?? this.feeDebit,
        feeCredit: feeCredit ?? this.feeCredit,
        feeCreditInstallments: feeCreditInstallments ?? this.feeCreditInstallments,
        reservePercent: reservePercent ?? this.reservePercent,
        sharedPercent: sharedPercent ?? this.sharedPercent,
        roundTo90: roundTo90 ?? this.roundTo90,
      );

  Map<String, dynamic> toMap() => {
        'key': 'store_config',
        'markup': markup,
        'min_margin': minMargin,
        'fee_debit': feeDebit,
        'fee_credit': feeCredit,
        'fee_credit_installments': feeCreditInstallments,
        'reserve_percent': reservePercent,
        'shared_percent': sharedPercent,
        'round_to_90': roundTo90 ? 1 : 0,
      };

  factory StoreConfig.fromMap(Map<String, dynamic> m) => StoreConfig(
        markup: asDouble(m['markup'], 2.2),
        minMargin: asDouble(m['min_margin'], 0.30),
        feeDebit: asDouble(m['fee_debit'], 0.0199),
        feeCredit: asDouble(m['fee_credit'], 0.0499),
        feeCreditInstallments: asDouble(m['fee_credit_installments'], 0.0899),
        reservePercent: asDouble(m['reserve_percent'], 0.10),
        sharedPercent: asDouble(m['shared_percent'], 0.0),
        roundTo90: m['round_to_90'] == null ? true : asBool(m['round_to_90']),
      );
}
