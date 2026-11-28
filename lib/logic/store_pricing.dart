import '../models/store.dart';

/// Calculadora de preço da loja: a partir do custo de uma peça, sugere o preço de
/// venda, mostra o lucro em cada forma de pagamento e até quanto dá para descontar.

/// Arredonda para cima até terminar em ,90 (ex.: 65,10 → 65,90; 66,00 → 66,90).
double roundUpTo90(double v) {
  if (v <= 0) return 0;
  final whole = v.floorToDouble();
  final candidate = whole + 0.90;
  return candidate + 1e-9 >= v ? candidate : candidate + 1;
}

/// Profit and margin of selling at [price] when the machine keeps [fee] (0–1).
class PriceOutcome {
  final double price;
  final double fee;
  final double cost;
  const PriceOutcome(this.price, this.fee, this.cost);

  double get feeValue => price * fee;
  double get net => price - feeValue;
  double get profit => net - cost;
  double get margin => price > 0 ? profit / price : 0;
}

class DiscountRow {
  final double percent; // 0.10 = 10%
  final PriceOutcome outcome; // no crédito (pior taxa à vista)
  final bool belowMinMargin;
  const DiscountRow(this.percent, this.outcome, this.belowMinMargin);
}

class PriceQuote {
  final double cost;
  final double suggested; // preço de venda sugerido
  final StoreConfig config;

  const PriceQuote(this.cost, this.suggested, this.config);

  PriceOutcome at(double price, double fee) => PriceOutcome(price, fee, cost);

  PriceOutcome get pix => at(suggested, 0);
  PriceOutcome get debit => at(suggested, config.feeDebit);
  PriceOutcome get credit => at(suggested, config.feeCredit);
  PriceOutcome get creditInstallments => at(suggested, config.feeCreditInstallments);

  /// Abaixo deste preço a venda no crédito parcelado dá prejuízo.
  double get breakEven {
    final f = config.feeCreditInstallments;
    return f >= 1 ? double.infinity : cost / (1 - f);
  }

  /// Menor preço que ainda mantém a margem mínima no crédito à vista.
  double get minPrice {
    final d = 1 - config.feeCredit - config.minMargin;
    return d <= 0 ? double.infinity : cost / d;
  }

  /// Desconto máximo (0–1) sobre o preço sugerido mantendo a margem mínima no crédito.
  double get maxDiscount {
    if (suggested <= 0 || minPrice.isInfinite) return 0;
    return (1 - minPrice / suggested).clamp(0.0, 1.0);
  }

  /// Valor por parcela no crédito parcelado.
  double installment(int n) => n <= 0 ? suggested : suggested / n;

  List<DiscountRow> discounts([List<double> steps = const [0.05, 0.10, 0.15, 0.20, 0.30]]) => [
        for (final p in steps)
          DiscountRow(
            p,
            at(suggested * (1 - p), config.feeCredit),
            at(suggested * (1 - p), config.feeCredit).margin < config.minMargin - 1e-9,
          ),
      ];
}

/// Preço sugerido para um custo: custo × markup, arredondado para ,90 se configurado.
double suggestedPrice(double cost, StoreConfig c, {double? markup}) {
  final raw = cost * (markup ?? c.markup);
  return c.roundTo90 ? roundUpTo90(raw) : (raw * 100).roundToDouble() / 100;
}

PriceQuote quote(double cost, StoreConfig c, {double? markup, double? price}) =>
    PriceQuote(cost, price ?? suggestedPrice(cost, c, markup: markup), c);
