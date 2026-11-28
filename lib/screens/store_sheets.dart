import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../logic/money.dart';
import '../logic/store_finance.dart';
import '../logic/store_pricing.dart';
import '../models/payment_card.dart';
import '../models/store.dart';
import '../models/transaction.dart' show PaymentMethod;
import '../providers/payment_card_provider.dart';
import '../providers/store_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/payment_method_selector.dart';
import '../widgets/ui.dart';

const storeColor = AppColors.primaryLight;

final _brl = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
String _pct(double v) => '${(v * 100).toStringAsFixed(v * 100 % 1 == 0 ? 0 : 1).replaceAll('.', ',')}%';
String _moneyText(double v) => v.toStringAsFixed(2).replaceAll('.', ',');

Future<void> _sheet(BuildContext context, Widget Function(BuildContext ctx, StateSetter setState) builder) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => Padding(
        padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: SingleChildScrollView(child: builder(ctx, setState)),
      ),
    ),
  );
}

Widget _choiceChips<T>(List<(T, String)> options, T selected, ValueChanged<T> onTap, {Color color = storeColor}) {
  return Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final (value, label) in options)
        ChoiceChip(
          label: Text(label),
          selected: value == selected,
          onSelected: (_) => onTap(value),
          selectedColor: color.withOpacity(0.18),
          labelStyle: AppText.body(size: 12.5, color: value == selected ? color : AppColors.textSecondary, weight: FontWeight.w600),
          side: BorderSide(color: value == selected ? color.withOpacity(0.6) : AppColors.surfaceBorder),
          showCheckmark: false,
        ),
    ],
  );
}

class _Line extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  final bool bold;
  final String? hint;
  const _Line(this.label, this.value, {this.color, this.bold = false, this.hint});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(TextSpan(children: [
              TextSpan(text: label, style: AppText.body(size: 13, color: bold ? AppColors.textPrimary : AppColors.textSecondary, weight: bold ? FontWeight.w700 : FontWeight.w500)),
              if (hint != null) TextSpan(text: '  $hint', style: AppText.body(size: 11.5, color: AppColors.textMuted)),
            ])),
          ),
          Text(value, style: AppText.figure(size: bold ? 15 : 13.5, color: color ?? AppColors.textPrimary)),
        ],
      ),
    );
  }
}

// ── Calculadora de preço ─────────────────────────────────────────────────────

/// Calculadora: digita o custo da peça e vê preço sugerido, lucro em cada forma de
/// pagamento e até quanto dá para dar de desconto.
void showPriceCalculator(BuildContext context, WidgetRef ref, {double? initialCost}) {
  final config = ref.read(storeProvider).config;
  final costCtrl = TextEditingController(text: initialCost == null ? '' : _moneyText(initialCost));
  final priceCtrl = TextEditingController();
  double markup = config.markup;
  bool customPrice = false;

  _sheet(context, (ctx, setState) {
    final cost = parseMoney(costCtrl.text) ?? 0;
    final typedPrice = parseMoney(priceCtrl.text);
    final q = quote(cost, config, markup: markup, price: customPrice ? typedPrice : null);
    final hasQuote = cost > 0 && q.suggested > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SheetTitle('Calculadora de preço', subtitle: 'Quanto cobrar e até quanto descontar'),
        TextField(
          controller: costCtrl,
          autofocus: initialCost == null,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: AppText.money(24, weight: FontWeight.w700),
          decoration: const InputDecoration(labelText: 'Quanto a peça custou?', prefixText: 'R\$ ', hintText: '0,00'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        Text('MARKUP (quantas vezes o custo)', style: AppText.label()),
        const SizedBox(height: 6),
        _choiceChips<double>(
          [for (final m in {2.0, config.markup, 2.5, 3.0}.toList()..sort()) (m, '${m.toStringAsFixed(1).replaceAll('.', ',')}×')],
          customPrice ? -1 : markup,
          (v) => setState(() {
            markup = v;
            customPrice = false;
            priceCtrl.clear();
          }),
        ),
        if (hasQuote) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: AppColors.surfaceLight, borderRadius: BorderRadius.circular(AppRadius.control)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(customPrice ? 'SEU PREÇO' : 'PREÇO SUGERIDO', style: AppText.label()),
                const SizedBox(height: 2),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(child: Text(_brl.format(q.suggested), style: AppText.money(30, weight: FontWeight.w700, color: storeColor))),
                    Text('lucro ${_brl.format(q.pix.profit)}', style: AppText.body(size: 12.5, color: AppColors.success, weight: FontWeight.w600)),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: priceCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Ou teste outro preço', prefixText: 'R\$ ', isDense: true),
                  onChanged: (v) => setState(() => customPrice = (parseMoney(v) ?? 0) > 0),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text('LUCRO POR FORMA DE PAGAMENTO', style: AppText.label()),
          const SizedBox(height: 4),
          _Line('Pix / dinheiro', _brl.format(q.pix.profit), hint: _pct(q.pix.margin), color: AppColors.success),
          _Line('Débito', _brl.format(q.debit.profit), hint: 'taxa ${_brl.format(q.debit.feeValue)}'),
          _Line('Crédito à vista', _brl.format(q.credit.profit), hint: 'taxa ${_brl.format(q.credit.feeValue)}'),
          _Line('Crédito 3×', _brl.format(q.creditInstallments.profit),
              hint: '3× de ${_brl.format(q.installment(3))}', color: q.creditInstallments.profit < 0 ? AppColors.danger : null),
          const Divider(height: 20),
          Text('DESCONTOS', style: AppText.label()),
          const SizedBox(height: 4),
          _Line('Desconto máximo', _pct(q.maxDiscount), bold: true, color: storeColor,
              hint: 'mantém ${_pct(config.minMargin)} de margem'),
          _Line('Preço mínimo', _brl.format(q.minPrice.isFinite ? q.minPrice : 0)),
          _Line('Abaixo disso dá prejuízo', _brl.format(q.breakEven.isFinite ? q.breakEven : 0), color: AppColors.danger),
          const SizedBox(height: 6),
          for (final d in q.discounts())
            _Line(
              '${_pct(d.percent)} off → ${_brl.format(d.outcome.price)}',
              _brl.format(d.outcome.profit),
              hint: d.belowMinMargin ? 'evite' : _pct(d.outcome.margin),
              color: d.outcome.profit < 0 ? AppColors.danger : (d.belowMinMargin ? AppColors.warning : AppColors.success),
            ),
          const SizedBox(height: 4),
          Text('Lucro dos descontos calculado no crédito à vista (pior caso sem parcelar).',
              style: AppText.body(size: 11, color: AppColors.textMuted)),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              showProductSheet(context, ref, presetCost: cost, presetPrice: q.suggested);
            },
            style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Cadastrar peça com esse preço'),
          ),
        ],
      ],
    );
  });
}

// ── Peça ────────────────────────────────────────────────────────────────────

void showProductSheet(BuildContext context, WidgetRef ref, {StoreProduct? product, double? presetCost, double? presetPrice}) {
  final config = ref.read(storeProvider).config;
  final cards = ref.read(paymentCardProvider).cards;
  final nameCtrl = TextEditingController(text: product?.name ?? '');
  final sizeCtrl = TextEditingController(text: product?.size ?? '');
  final colorCtrl = TextEditingController(text: product?.color ?? '');
  final costCtrl = TextEditingController(text: _moneyText(product?.cost ?? presetCost ?? 0).replaceAll(RegExp(r'^0,00$'), ''));
  final priceCtrl = TextEditingController(text: _moneyText(product?.price ?? presetPrice ?? 0).replaceAll(RegExp(r'^0,00$'), ''));
  final stockCtrl = TextEditingController(text: product == null ? '1' : '');
  String kind = product?.kind ?? storeKinds.first;
  bool priceTouched = product != null || presetPrice != null;
  bool recordPurchase = true;
  PaymentMethod? payMethod = PaymentMethod.pix;
  PaymentCard? card;
  int installments = 1;
  final isNew = product == null;

  _sheet(context, (ctx, setState) {
    final cost = parseMoney(costCtrl.text) ?? 0;
    final price = parseMoney(priceCtrl.text) ?? 0;
    final suggestion = cost > 0 ? suggestedPrice(cost, config) : 0.0;
    final qty = int.tryParse(stockCtrl.text.trim()) ?? 0;
    final margin = price > 0 ? (price - cost) / price : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTitle(isNew ? 'Nova peça' : 'Editar peça', subtitle: isNew ? 'Cadastre uma vez, venda com um toque' : product.name),
        TextField(controller: nameCtrl, autofocus: isNew, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Nome da peça', hintText: 'ex: Vestido midi floral'), onChanged: (_) => setState(() {})),
        const SizedBox(height: 10),
        _choiceChips<String>([for (final k in storeKinds) (k, k)], kind, (v) => setState(() => kind = v)),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: TextField(controller: sizeCtrl, decoration: const InputDecoration(labelText: 'Tamanho (opcional)', hintText: 'P, M, 38…'))),
          const SizedBox(width: 10),
          Expanded(child: TextField(controller: colorCtrl, decoration: const InputDecoration(labelText: 'Cor (opcional)'))),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: TextField(
              controller: costCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Custo', prefixText: 'R\$ '),
              onChanged: (_) => setState(() {
                final c = parseMoney(costCtrl.text) ?? 0;
                if (!priceTouched && c > 0) priceCtrl.text = _moneyText(suggestedPrice(c, config));
              }),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: priceCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Preço de venda', prefixText: 'R\$ '),
              onChanged: (_) => setState(() => priceTouched = true),
            ),
          ),
        ]),
        if (cost > 0) ...[
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: Text(
                price > 0
                    ? 'Lucro ${_brl.format(price - cost)} por peça · margem ${_pct(margin)}'
                    : 'Sugerido: ${_brl.format(suggestion)}',
                style: AppText.body(size: 12, color: margin < config.minMargin && price > 0 ? AppColors.warning : AppColors.textMuted),
              ),
            ),
            if ((price - suggestion).abs() > 0.009)
              TextButton(
                onPressed: () => setState(() {
                  priceCtrl.text = _moneyText(suggestion);
                  priceTouched = false;
                }),
                child: Text('Usar ${_brl.format(suggestion)}'),
              ),
          ]),
        ],
        if (isNew) ...[
          const SizedBox(height: 10),
          TextField(
            controller: stockCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Quantas peças você tem', suffixText: 'un.'),
            onChanged: (_) => setState(() {}),
          ),
          if (qty > 0 && cost > 0) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: recordPurchase,
              onChanged: (v) => setState(() => recordPurchase = v),
              title: Text('Lançar a compra (${_brl.format(cost * qty)}) nos gastos da Loja', style: AppText.body(size: 13)),
              subtitle: Text('Desligue se já lançou essa compra antes.', style: AppText.body(size: 11.5, color: AppColors.textMuted)),
            ),
            if (recordPurchase)
              PaymentMethodSelector(
                selectedMethod: payMethod,
                selectedCard: card,
                cards: cards,
                installments: installments,
                onMethodChanged: (m) => setState(() {
                  payMethod = m;
                  if (m != PaymentMethod.credit) {
                    card = null;
                    installments = 1;
                  }
                }),
                onCardChanged: (c) => setState(() => card = c),
                onInstallmentsChanged: (v) => setState(() => installments = v),
              ),
          ],
        ],
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: nameCtrl.text.trim().isEmpty || price <= 0
              ? null
              : () async {
                  final name = nameCtrl.text.trim();
                  final notifier = ref.read(storeProvider.notifier);
                  final saved = StoreProduct(
                    id: product?.id ?? const Uuid().v4(),
                    name: name,
                    kind: kind,
                    size: sizeCtrl.text.trim().isEmpty ? null : sizeCtrl.text.trim(),
                    color: colorCtrl.text.trim().isEmpty ? null : colorCtrl.text.trim(),
                    cost: cost,
                    price: price,
                    stock: product?.stock ?? (qty < 0 ? 0 : qty),
                    notes: product?.notes,
                    createdAt: product?.createdAt ?? DateTime.now(),
                  );
                  Navigator.pop(ctx);
                  await notifier.saveProduct(saved);
                  if (isNew && qty > 0 && cost > 0 && recordPurchase) {
                    await notifier.addStoreExpense(
                      description: 'Mercadoria: $name ×$qty',
                      amount: cost * qty,
                      category: storeMerchCategory,
                      paymentMethod: payMethod,
                      card: card,
                      installments: installments,
                    );
                  }
                },
          style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          child: Text(isNew ? 'Cadastrar peça' : 'Salvar'),
        ),
        if (!isNew) ...[
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  showRestockSheet(context, ref, product);
                },
                icon: const Icon(Icons.add_box_rounded, size: 18),
                label: const Text('Repor estoque'),
              ),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: ctx,
                  builder: (d) => AlertDialog(
                    title: const Text('Apagar peça?'),
                    content: Text('"${product.name}" sai do catálogo. As vendas já feitas continuam no histórico.', style: AppText.body()),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
                      TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Apagar', style: TextStyle(color: AppColors.danger))),
                    ],
                  ),
                );
                if (ok == true) {
                  if (ctx.mounted) Navigator.pop(ctx);
                  await ref.read(storeProvider.notifier).deleteProduct(product.id);
                }
              },
              icon: const Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.danger),
              label: const Text('Apagar', style: TextStyle(color: AppColors.danger)),
            ),
          ]),
        ],
      ],
    );
  });
}

// ── Reposição ───────────────────────────────────────────────────────────────

void showRestockSheet(BuildContext context, WidgetRef ref, StoreProduct product) {
  final config = ref.read(storeProvider).config;
  final cards = ref.read(paymentCardProvider).cards;
  final qtyCtrl = TextEditingController(text: '1');
  final costCtrl = TextEditingController(text: _moneyText(product.cost));
  final priceCtrl = TextEditingController(text: _moneyText(product.price));
  PaymentMethod? payMethod = PaymentMethod.pix;
  PaymentCard? card;
  int installments = 1;

  _sheet(context, (ctx, setState) {
    final qty = int.tryParse(qtyCtrl.text.trim()) ?? 0;
    final unitCost = parseMoney(costCtrl.text) ?? 0;
    final newCost = qty > 0 ? averageCost(product, qty, unitCost) : product.cost;
    final price = parseMoney(priceCtrl.text) ?? product.price;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTitle('Repor estoque', subtitle: '${product.name} · hoje ${product.stock} un.'),
        Row(children: [
          Expanded(child: TextField(controller: qtyCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Quantidade', suffixText: 'un.'), onChanged: (_) => setState(() {}))),
          const SizedBox(width: 10),
          Expanded(child: TextField(controller: costCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Custo de cada', prefixText: 'R\$ '), onChanged: (_) => setState(() {}))),
        ]),
        const SizedBox(height: 10),
        TextField(controller: priceCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Preço de venda', prefixText: 'R\$ '), onChanged: (_) => setState(() {})),
        const SizedBox(height: 6),
        Text(
          'Total da compra ${_brl.format(unitCost * qty)} · custo médio fica ${_brl.format(newCost)} · '
          'sugerido ${_brl.format(suggestedPrice(newCost, config))}',
          style: AppText.body(size: 12, color: AppColors.textMuted),
        ),
        const SizedBox(height: 12),
        PaymentMethodSelector(
          selectedMethod: payMethod,
          selectedCard: card,
          cards: cards,
          installments: installments,
          onMethodChanged: (m) => setState(() {
            payMethod = m;
            if (m != PaymentMethod.credit) {
              card = null;
              installments = 1;
            }
          }),
          onCardChanged: (c) => setState(() => card = c),
          onInstallmentsChanged: (v) => setState(() => installments = v),
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: qty <= 0 || unitCost <= 0
              ? null
              : () {
                  Navigator.pop(ctx);
                  ref.read(storeProvider.notifier).restock(
                        product: product,
                        quantity: qty,
                        unitCost: unitCost,
                        newPrice: price > 0 ? price : null,
                        paymentMethod: payMethod,
                        card: card,
                        installments: installments,
                      );
                },
          style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          child: Text(qty > 0 ? 'Repor $qty peça${qty == 1 ? '' : 's'}' : 'Repor'),
        ),
      ],
    );
  });
}

// ── Venda ───────────────────────────────────────────────────────────────────

class _CartItem {
  final StoreProduct? product;
  final String name;
  final double price;
  final double cost;
  int qty;
  _CartItem({this.product, required this.name, required this.price, required this.cost}) : qty = 1;
}

void showSaleSheet(BuildContext context, WidgetRef ref, {StoreProduct? start}) {
  final store = ref.read(storeProvider);
  final config = store.config;
  final cart = <_CartItem>[if (start != null) _CartItem(product: start, name: start.name, price: start.price, cost: start.cost)];
  final searchCtrl = TextEditingController();
  final clientCtrl = TextEditingController();
  final discountCtrl = TextEditingController();
  StorePay pay = StorePay.pix;
  int installments = 1;
  bool fromAppointment = false;

  void addProduct(StoreProduct p) {
    final existing = cart.where((c) => c.product?.id == p.id);
    if (existing.isNotEmpty) {
      existing.first.qty++;
    } else {
      cart.add(_CartItem(product: p, name: p.name, price: p.price, cost: p.cost));
    }
  }

  _sheet(context, (ctx, setState) {
    final query = searchCtrl.text.trim().toLowerCase();
    final available = store.products
        .where((p) => p.stock > 0 && (query.isEmpty || '${p.name} ${p.variant} ${p.kind}'.toLowerCase().contains(query)))
        .take(query.isEmpty ? 6 : 12)
        .toList();
    final subtotal = cart.fold(0.0, (s, c) => s + c.price * c.qty);
    final costTotal = cart.fold(0.0, (s, c) => s + c.cost * c.qty);
    final discount = (parseMoney(discountCtrl.text) ?? 0).clamp(0.0, subtotal);
    final total = subtotal - discount;
    final fee = total * config.feeFor(pay, installments);
    final profit = total - fee - costTotal;
    final cartQuote = costTotal > 0 && subtotal > 0 ? PriceQuote(costTotal, subtotal, config) : null;
    final canSave = cart.isNotEmpty && total > 0 && (pay != StorePay.fiado || clientCtrl.text.trim().isNotEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTitle('Nova venda', subtitle: 'Escolha as peças e a forma de pagamento'),
        TextField(
          controller: searchCtrl,
          decoration: const InputDecoration(labelText: 'Buscar peça', prefixIcon: Icon(Icons.search_rounded), isDense: true),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        if (store.products.isEmpty)
          Text('Nenhuma peça cadastrada ainda. Use "Peça avulsa" ou cadastre suas peças.', style: AppText.body(size: 12.5, color: AppColors.textMuted))
        else
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final p in available)
                ActionChip(
                  avatar: const Icon(Icons.add_rounded, size: 16, color: storeColor),
                  label: Text('${p.name}${p.variant.isEmpty ? '' : ' (${p.variant})'} · ${_brl.format(p.price)}'),
                  labelStyle: AppText.body(size: 12, color: AppColors.textPrimary),
                  onPressed: () => setState(() => addProduct(p)),
                ),
            ],
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () async {
              final item = await _askLooseItem(ctx, config);
              if (item != null) setState(() => cart.add(item));
            },
            icon: const Icon(Icons.edit_note_rounded, size: 18),
            label: const Text('Peça avulsa (sem cadastro)'),
          ),
        ),
        if (cart.isNotEmpty) ...[
          const Divider(height: 12),
          for (final c in cart)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.name, style: AppText.body(size: 13.5, color: AppColors.textPrimary, weight: FontWeight.w600)),
                    Text('${_brl.format(c.price)} cada${c.product != null && c.qty > c.product!.stock ? ' · só ${c.product!.stock} em estoque' : ''}',
                        style: AppText.body(size: 11.5, color: c.product != null && c.qty > c.product!.stock ? AppColors.warning : AppColors.textMuted)),
                  ]),
                ),
                IconButton(
                  onPressed: () => setState(() => c.qty > 1 ? c.qty-- : cart.remove(c)),
                  icon: Icon(c.qty > 1 ? Icons.remove_circle_outline_rounded : Icons.delete_outline_rounded, size: 20),
                ),
                Text('${c.qty}', style: AppText.figure(size: 14)),
                IconButton(onPressed: () => setState(() => c.qty++), icon: const Icon(Icons.add_circle_outline_rounded, size: 20)),
              ]),
            ),
          const SizedBox(height: 8),
          Text('PAGAMENTO', style: AppText.label()),
          const SizedBox(height: 6),
          _choiceChips<StorePay>([for (final p in StorePay.values) (p, p.label)], pay, (v) => setState(() {
                pay = v;
                if (v != StorePay.credito) installments = 1;
              })),
          if (pay == StorePay.credito) ...[
            const SizedBox(height: 8),
            _choiceChips<int>([for (final n in [1, 2, 3, 4, 5, 6]) (n, n == 1 ? 'À vista' : '$n×')], installments, (v) => setState(() => installments = v)),
          ],
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: TextField(
                controller: discountCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Desconto',
                  prefixText: 'R\$ ',
                  isDense: true,
                  helperText: cartQuote == null ? null : 'máx. ${_brl.format(subtotal * cartQuote.maxDiscount)} (${_pct(cartQuote.maxDiscount)})',
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 6),
            for (final p in const [0.05, 0.10])
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: OutlinedButton(
                  onPressed: () => setState(() => discountCtrl.text = _moneyText(subtotal * p)),
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10), minimumSize: const Size(0, 40)),
                  child: Text(_pct(p)),
                ),
              ),
          ]),
          const SizedBox(height: 10),
          TextField(
            controller: clientCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: pay == StorePay.fiado ? 'Cliente (obrigatório no fiado)' : 'Cliente (opcional)', isDense: true),
            onChanged: (_) => setState(() {}),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: fromAppointment,
            onChanged: (v) => setState(() => fromAppointment = v),
            title: Text('Cliente veio para atendimento', style: AppText.body(size: 13)),
          ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: AppColors.surfaceLight, borderRadius: BorderRadius.circular(AppRadius.control)),
            child: Column(children: [
              if (discount > 0) _Line('Subtotal', _brl.format(subtotal)),
              if (discount > 0) _Line('Desconto', '− ${_brl.format(discount)}', color: AppColors.warning),
              _Line('Total', _brl.format(total), bold: true),
              if (pay == StorePay.credito && installments > 1) _Line('Parcelas', '$installments× de ${_brl.format(total / installments)}'),
              if (fee > 0) _Line('Taxa da maquininha', '− ${_brl.format(fee)}'),
              _Line('Custo das peças', '− ${_brl.format(costTotal)}'),
              _Line('Lucro da venda', _brl.format(profit), bold: true, color: profit >= 0 ? AppColors.success : AppColors.danger),
            ]),
          ),
        ],
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: !canSave
              ? null
              : () {
                  // Spread the discount over the pieces proportionally to their value.
                  final lines = <SaleLine>[];
                  for (final c in cart) {
                    final share = subtotal > 0 ? (c.price * c.qty) / subtotal : 0;
                    lines.add(SaleLine(
                      product: c.product,
                      name: c.product == null ? c.name : '${c.name}${c.product!.variant.isEmpty ? '' : ' (${c.product!.variant})'}',
                      quantity: c.qty,
                      unitPrice: c.price,
                      unitCost: c.cost,
                      discount: discount * share,
                    ));
                  }
                  Navigator.pop(ctx);
                  ref.read(storeProvider.notifier).registerSale(
                        lines: lines,
                        pay: pay,
                        installments: installments,
                        clientName: clientCtrl.text.trim().isEmpty ? null : clientCtrl.text.trim(),
                        fromAppointment: fromAppointment,
                      );
                },
          style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          child: Text(cart.isEmpty ? 'Adicione uma peça' : 'Registrar venda · ${_brl.format(total)}'),
        ),
      ],
    );
  });
}

Future<_CartItem?> _askLooseItem(BuildContext context, StoreConfig config) {
  final nameCtrl = TextEditingController();
  final priceCtrl = TextEditingController();
  final costCtrl = TextEditingController();
  return showDialog<_CartItem>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Peça avulsa'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: nameCtrl, autofocus: true, decoration: const InputDecoration(labelText: 'O que vendeu')),
        TextField(controller: priceCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Preço', prefixText: 'R\$ ')),
        TextField(controller: costCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Quanto custou (para o lucro)', prefixText: 'R\$ ')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
        TextButton(
          onPressed: () {
            final price = parseMoney(priceCtrl.text) ?? 0;
            if (nameCtrl.text.trim().isEmpty || price <= 0) return;
            Navigator.pop(d, _CartItem(name: nameCtrl.text.trim(), price: price, cost: parseMoney(costCtrl.text) ?? 0));
          },
          child: const Text('Adicionar'),
        ),
      ],
    ),
  );
}

// ── Gasto da loja ───────────────────────────────────────────────────────────

const storeExpenseCategories = ['Estrutura', 'Mercadoria', 'Embalagem', 'Divulgação', 'Outros'];

void showStoreExpenseSheet(BuildContext context, WidgetRef ref) {
  final cards = ref.read(paymentCardProvider).cards;
  final descCtrl = TextEditingController();
  final amountCtrl = TextEditingController();
  String category = storeExpenseCategories.first;
  PaymentMethod? payMethod = PaymentMethod.pix;
  PaymentCard? card;
  int installments = 1;

  _sheet(context, (ctx, setState) {
    final amount = parseMoney(amountCtrl.text) ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTitle('Gasto da Loja', subtitle: 'Expositor, cabides, sacolas, divulgação…'),
        TextField(controller: descCtrl, autofocus: true, decoration: const InputDecoration(labelText: 'Descrição', hintText: 'ex: Painel expositor'), onChanged: (_) => setState(() {})),
        const SizedBox(height: 10),
        TextField(controller: amountCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Valor total', prefixText: 'R\$ '), onChanged: (_) => setState(() {})),
        const SizedBox(height: 10),
        _choiceChips<String>([for (final c in storeExpenseCategories) (c, c)], category, (v) => setState(() => category = v)),
        if (category == storeMerchCategory)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Dica: para peças cadastradas, use "Repor" na peça — o estoque sobe junto.',
                style: AppText.body(size: 11.5, color: AppColors.textMuted)),
          ),
        const SizedBox(height: 12),
        PaymentMethodSelector(
          selectedMethod: payMethod,
          selectedCard: card,
          cards: cards,
          installments: installments,
          onMethodChanged: (m) => setState(() {
            payMethod = m;
            if (m != PaymentMethod.credit) {
              card = null;
              installments = 1;
            }
          }),
          onCardChanged: (c) => setState(() => card = c),
          onInstallmentsChanged: (v) => setState(() => installments = v),
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: amount <= 0 || descCtrl.text.trim().isEmpty
              ? null
              : () {
                  Navigator.pop(ctx);
                  ref.read(storeProvider.notifier).addStoreExpense(
                        description: descCtrl.text.trim(),
                        amount: amount,
                        category: category,
                        paymentMethod: payMethod,
                        card: card,
                        installments: installments,
                      );
                },
          style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          child: Text(installments > 1 ? 'Lançar gasto ($installments parcelas)' : 'Lançar gasto'),
        ),
      ],
    );
  });
}

// ── Configuração ────────────────────────────────────────────────────────────

void showStoreConfigSheet(BuildContext context, WidgetRef ref) {
  final c = ref.read(storeProvider).config;
  String p(double v) => (v * 100).toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '').replaceAll('.', ',');
  final markupCtrl = TextEditingController(text: c.markup.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '').replaceAll('.', ','));
  final minMarginCtrl = TextEditingController(text: p(c.minMargin));
  final debitCtrl = TextEditingController(text: p(c.feeDebit));
  final creditCtrl = TextEditingController(text: p(c.feeCredit));
  final instCtrl = TextEditingController(text: p(c.feeCreditInstallments));
  final reserveCtrl = TextEditingController(text: p(c.reservePercent));
  final sharedCtrl = TextEditingController(text: p(c.sharedPercent));
  bool round90 = c.roundTo90;

  Widget field(TextEditingController ctrl, String label, {String suffix = '%'}) => TextField(
        controller: ctrl,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label, suffixText: suffix, isDense: true),
      );

  _sheet(context, (ctx, setState) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTitle('Configurar Loja'),
        Text('PREÇO', style: AppText.label()),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: field(markupCtrl, 'Markup', suffix: '× custo')),
          const SizedBox(width: 10),
          Expanded(child: field(minMarginCtrl, 'Margem mínima')),
        ]),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: round90,
          onChanged: (v) => setState(() => round90 = v),
          title: Text('Arredondar preço para ,90', style: AppText.body(size: 13)),
        ),
        Text('TAXAS DA MAQUININHA', style: AppText.label()),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: field(debitCtrl, 'Débito')),
          const SizedBox(width: 8),
          Expanded(child: field(creditCtrl, 'Crédito')),
          const SizedBox(width: 8),
          Expanded(child: field(instCtrl, 'Parcelado')),
        ]),
        const SizedBox(height: 16),
        Text('DIVISÃO', style: AppText.label()),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: field(reserveCtrl, 'Reserva do lucro')),
          const SizedBox(width: 10),
          Expanded(child: field(sharedCtrl, 'Loja paga dos compartilhados')),
        ]),
        const SizedBox(height: 6),
        Text('Compartilhados são gastos do Studio marcados assim (aluguel, luz…). A Loja assume esse % deles.',
            style: AppText.body(size: 11.5, color: AppColors.textMuted)),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: () {
            double pc(TextEditingController t, double fallback) {
              final v = parseMoney(t.text);
              return v == null ? fallback : (v / 100).clamp(0.0, 0.95);
            }

            final markup = parseMoney(markupCtrl.text);
            Navigator.pop(ctx);
            ref.read(storeProvider.notifier).saveConfig(c.copyWith(
                  markup: markup != null && markup >= 1 ? markup : c.markup,
                  minMargin: pc(minMarginCtrl, c.minMargin),
                  feeDebit: pc(debitCtrl, c.feeDebit),
                  feeCredit: pc(creditCtrl, c.feeCredit),
                  feeCreditInstallments: pc(instCtrl, c.feeCreditInstallments),
                  reservePercent: pc(reserveCtrl, c.reservePercent),
                  sharedPercent: pc(sharedCtrl, c.sharedPercent),
                  roundTo90: round90,
                ));
          },
          style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          child: const Text('Salvar'),
        ),
      ],
    );
  });
}
