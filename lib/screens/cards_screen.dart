import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../theme/app_theme.dart';
import '../widgets/ui.dart';
import '../providers/payment_card_provider.dart';
import '../providers/finance_provider.dart';
import '../models/payment_card.dart';
import '../models/transaction.dart';
import '../logic/money.dart';
import '../logic/card_bills.dart';

class CardsScreen extends ConsumerWidget {
  const CardsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cardState = ref.watch(paymentCardProvider);
    final finance = ref.watch(financeProvider);
    final fmt = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

    final now = DateTime.now();
    final allBills = [
      for (final c in cardState.cards) cardBillsAt(c, finance.transactions, cardState.billPayments, now),
    ];
    final closedToPay = allBills.fold(0.0, (s, b) => s + (b.toPay != null && !b.toPay!.isPaid ? b.toPay!.total : 0.0));
    final openTotal = allBills.fold(0.0, (s, b) => s + (b.open.isPaid ? 0.0 : b.open.total));
    final upcomingDues = [
      for (final b in allBills)
        for (final bill in [b.toPay, b.open])
          if (bill != null && !bill.isPaid && bill.total > 0) bill,
    ]..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    final next = upcomingDues.isEmpty ? null : upcomingDues.first;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: cardState.isLoading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  ScreenHeader(
                    title: 'Cartões',
                    subtitle: cardState.cards.isEmpty
                        ? 'Faturas com fechamento e vencimento'
                        : '${cardState.cards.length} cartão${cardState.cards.length > 1 ? 'es' : ''} · toque no valor para corrigir',
                    action: PillButton(label: 'Novo', icon: Icons.add_rounded, onTap: () => _showAddCardSheet(context, ref)),
                  ),
                  if (cardState.cards.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 80),
                      child: EmptyState(
                        icon: Icons.credit_card_outlined,
                        title: 'Nenhum cartão cadastrado',
                        hint: 'Cadastre o dia de fechamento e de vencimento: o app monta cada fatura sozinho.',
                      ),
                    )
                  else ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.lg, AppSpace.gutter, 0),
                      child: StatRow(stats: [
                        StatTile(
                          label: 'A pagar',
                          caption: 'faturas fechadas',
                          value: fmt.format(closedToPay),
                          color: closedToPay > 0 ? AppColors.warning : AppColors.textPrimary,
                        ),
                        StatTile(label: 'Abertas', value: fmt.format(openTotal), caption: 'em andamento'),
                        StatTile(
                          label: 'Vence',
                          value: next == null ? '—' : DateFormat('dd/MM').format(next.dueDate),
                          caption: next?.card.name,
                        ),
                      ]),
                    ),
                    for (var i = 0; i < cardState.cards.length; i++)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.md, AppSpace.gutter, 0),
                        child: _CardTile(
                          card: cardState.cards[i],
                          bills: allBills[i],
                          color: _hexColor(cardState.cards[i].color),
                          fmt: fmt,
                          onEdit: () => _showEditCardSheet(context, ref, cardState.cards[i]),
                          onDelete: () => ref.read(paymentCardProvider.notifier).delete(cardState.cards[i].id),
                          onAdjust: (bill) => _showAdjustBillSheet(context, ref, bill),
                        ),
                      ),
                  ],
                ],
              ),
      ),
    );
  }

  void _showAddCardSheet(BuildContext context, WidgetRef ref) {
    final nameCtrl = TextEditingController();
    final lastFourCtrl = TextEditingController();
    int closingDay = 1;
    int dueDay = 10;
    String selectedColor = '#7C3AED';

    final colors = [
      '#7C3AED', '#2563EB', '#DC2626', '#059669',
      '#D97706', '#DB2777', '#0891B2', '#65A30D',
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SheetTitle('Novo cartão'),
                TextField(
                  controller: nameCtrl,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: const InputDecoration(labelText: 'Nome do cartão', hintText: 'ex: Nubank, Itaú'),
                  autofocus: true,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: lastFourCtrl,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: const InputDecoration(labelText: 'Últimos 4 dígitos (opcional)', hintText: '0000'),
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: _DaySelector(
                        label: 'Dia de fechamento',
                        value: closingDay,
                        onChanged: (v) => setS(() => closingDay = v),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _DaySelector(
                        label: 'Dia de vencimento',
                        value: dueDay,
                        onChanged: (v) => setS(() => dueDay = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text('Cor', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: colors.map((c) {
                    final isSelected = c == selectedColor;
                    return GestureDetector(
                      onTap: () => setS(() => selectedColor = c),
                      child: Container(
                        width: 32, height: 32,
                        decoration: BoxDecoration(
                          color: _hexColor(c),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isSelected ? Colors.white : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () {
                    if (nameCtrl.text.isEmpty) return;
                    ref.read(paymentCardProvider.notifier).add(PaymentCard(
                      id: const Uuid().v4(),
                      name: nameCtrl.text.trim(),
                      lastFour: lastFourCtrl.text.isEmpty ? null : lastFourCtrl.text.trim(),
                      closingDay: closingDay,
                      dueDay: dueDay,
                      color: selectedColor,
                    ));
                    Navigator.pop(ctx);
                  },
                  style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  child: const Text('Salvar cartão'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showEditCardSheet(BuildContext context, WidgetRef ref, PaymentCard card) {
    final nameCtrl = TextEditingController(text: card.name);
    final lastFourCtrl = TextEditingController(text: card.lastFour ?? '');
    int closingDay = card.closingDay;
    int dueDay = card.dueDay;
    String selectedColor = card.color;

    final colors = [
      '#7C3AED', '#2563EB', '#DC2626', '#059669',
      '#D97706', '#DB2777', '#0891B2', '#65A30D',
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SheetTitle('Editar cartão'),
                TextField(
                  controller: nameCtrl,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: const InputDecoration(labelText: 'Nome do cartão'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: lastFourCtrl,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: const InputDecoration(labelText: 'Últimos 4 dígitos (opcional)'),
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: _DaySelector(
                        label: 'Dia de fechamento',
                        value: closingDay,
                        onChanged: (v) => setS(() => closingDay = v),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _DaySelector(
                        label: 'Dia de vencimento',
                        value: dueDay,
                        onChanged: (v) => setS(() => dueDay = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text('Cor', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: colors.map((c) {
                    final isSelected = c == selectedColor;
                    return GestureDetector(
                      onTap: () => setS(() => selectedColor = c),
                      child: Container(
                        width: 32, height: 32,
                        decoration: BoxDecoration(
                          color: _hexColor(c),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isSelected ? Colors.white : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () {
                    if (nameCtrl.text.isEmpty) return;
                    ref.read(paymentCardProvider.notifier).update(PaymentCard(
                      id: card.id,
                      name: nameCtrl.text.trim(),
                      lastFour: lastFourCtrl.text.isEmpty ? null : lastFourCtrl.text.trim(),
                      closingDay: closingDay,
                      dueDay: dueDay,
                      color: selectedColor,
                    ));
                    Navigator.pop(ctx);
                  },
                  style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  child: const Text('Salvar alterações'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
  void _showAdjustBillSheet(BuildContext context, WidgetRef ref, CardBill bill) {
    final fmt = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
    final card = bill.card;
    final currentTotal = bill.total;
    final newTotalCtrl = TextEditingController(text: currentTotal.toStringAsFixed(2).replaceAll('.', ','));
    final dueLabel = DateFormat('dd/MM').format(bill.dueDate);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Corrigir fatura — ${card.name}', style: AppText.title(size: 17)),
            const SizedBox(height: 8),
            Text('Fatura com vencimento em $dueLabel: ${fmt.format(currentTotal)}', style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
            const SizedBox(height: 16),
            TextField(
              controller: newTotalCtrl,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(labelText: 'Valor correto da fatura (R\$)', hintText: '0,00'),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              autofocus: true,
            ),
            const SizedBox(height: 8),
            const Text(
              'O app lança um ajuste nessa fatura para ela bater com o valor do banco. '
              'Valores menores entram como estorno (reduzem os gastos do mês).',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () {
                final text = newTotalCtrl.text.trim();
                final newTotal = RegExp(r'^[R$\s]*0+([.,]0+)?$').hasMatch(text) ? 0.0 : parseMoney(text);
                if (newTotal == null) return;
                final diff = roundCents(newTotal - currentTotal);
                if (diff == 0) {
                  Navigator.pop(ctx);
                  return;
                }
                ref.read(financeProvider.notifier).addTransaction(Transaction(
                  id: const Uuid().v4(),
                  description: diff > 0
                      ? 'Ajuste fatura ${card.name} $dueLabel (+${fmt.format(diff.abs())})'
                      : 'Estorno/ajuste fatura ${card.name} $dueLabel (-${fmt.format(diff.abs())})',
                  amount: diff.abs(),
                  type: diff > 0 ? TransactionType.expense : TransactionType.income,
                  date: bill.dateInsideCycle(DateTime.now()),
                  category: 'ajuste_fatura',
                  paymentMethod: PaymentMethod.credit,
                  cardId: card.id,
                ));
                Navigator.pop(ctx);
              },
              style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              child: const Text('Corrigir fatura'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CardTile extends StatelessWidget {
  final PaymentCard card;
  final CardBillsNow bills;
  final Color color;
  final NumberFormat fmt;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<CardBill> onAdjust;

  const _CardTile({
    required this.card,
    required this.bills,
    required this.color,
    required this.fmt,
    required this.onEdit,
    required this.onDelete,
    required this.onAdjust,
  });

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Panel(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 4, 12),
            child: Row(
              children: [
                _MiniCard(color: color, lastFour: card.lastFour),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(card.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.section()),
                      const SizedBox(height: 2),
                      Text('Fecha dia ${card.closingDay} · vence dia ${card.dueDay}',
                          style: AppText.body(size: 12, color: AppColors.textMuted)),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Opções do cartão',
                  icon: const Icon(Icons.more_vert_rounded, color: AppColors.textMuted, size: 20),
                  color: AppColors.surfaceLight,
                  onSelected: (v) {
                    if (v == 'edit') onEdit();
                    if (v == 'delete') {
                      showDialog(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Remover cartão?'),
                          content: Text('Os lançamentos continuam em Finanças, mas deixam de aparecer em faturas.',
                              style: AppText.body()),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
                            TextButton(
                              onPressed: () {
                                Navigator.pop(ctx);
                                onDelete();
                              },
                              child: const Text('Remover', style: TextStyle(color: AppColors.danger)),
                            ),
                          ],
                        ),
                      );
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Editar cartão')),
                    PopupMenuItem(value: 'delete', child: Text('Remover', style: TextStyle(color: AppColors.danger))),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (bills.toPay != null) ...[
            _BillSection(bill: bills.toPay!, now: now, color: color, fmt: fmt, onAdjust: onAdjust),
            const Divider(height: 1),
          ],
          _BillSection(bill: bills.open, now: now, color: color, fmt: fmt, onAdjust: onAdjust),
        ],
      ),
    );
  }
}

/// Tiny credit-card silhouette in the card's own color: chip + last digits.
class _MiniCard extends StatelessWidget {
  final Color color;
  final String? lastFour;
  const _MiniCard({required this.color, this.lastFour});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 58,
      height: 38,
      padding: const EdgeInsets.fromLTRB(7, 6, 7, 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.85),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: Colors.white.withOpacity(0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            width: 11,
            height: 8,
            decoration: BoxDecoration(color: const Color(0xFFE9D9A6), borderRadius: BorderRadius.circular(2)),
          ),
          Text(lastFour != null ? '•• $lastFour' : '••••',
              style: AppText.figure(size: 8.5, color: Colors.white.withOpacity(0.92), weight: FontWeight.w700)),
        ],
      ),
    );
  }
}

/// One bill inside a card tile: status, closing/due dates, amount and the "paid" toggle.
class _BillSection extends ConsumerWidget {
  final CardBill bill;
  final DateTime now;
  final Color color;
  final NumberFormat fmt;
  final ValueChanged<CardBill> onAdjust;

  const _BillSection({required this.bill, required this.now, required this.color, required this.fmt, required this.onAdjust});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final closed = bill.isClosedAt(now);
    final days = bill.daysUntilDueAt(now);
    final dateFmt = DateFormat('dd/MM');
    final weekday = DateFormat('EEE', 'pt_BR').format(bill.dueDate).replaceAll('.', '');

    final (String badge, Tone tone) = bill.isPaid
        ? ('Paga', Tone.good)
        : days < 0
            ? ('Atrasada ${-days}d', Tone.bad)
            : days == 0
                ? ('Vence hoje', Tone.bad)
                : days == 1
                    ? ('Vence amanhã', Tone.bad)
                    : ('Vence em $days dias', days <= 7 ? Tone.warn : Tone.neutral);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text((closed ? 'Fatura fechada' : 'Fatura aberta').toUpperCase(),
                  style: AppText.label(color: closed ? AppColors.textSecondary : AppColors.textMuted)),
              const Spacer(),
              StatusChip(label: badge, tone: tone),
            ],
          ),
          const SizedBox(height: 6),
          InkWell(
            onTap: () => onAdjust(bill),
            borderRadius: BorderRadius.circular(8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(fmt.format(bill.total),
                        style: AppText.money(closed ? 24 : 20, color: closed ? AppColors.textPrimary : AppColors.textSecondary)),
                  ),
                ),
                const SizedBox(width: 6),
                const Padding(
                  padding: EdgeInsets.only(bottom: 4),
                  child: Icon(Icons.edit_outlined, size: 14, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            closed
                ? 'Fechou ${dateFmt.format(bill.closingDate)} · vence $weekday ${dateFmt.format(bill.dueDate)}'
                : 'Fecha ${dateFmt.format(bill.closingDate)} · vence $weekday ${dateFmt.format(bill.dueDate)} · ainda recebe compras',
            style: AppText.body(size: 11.5, color: AppColors.textMuted),
          ),
          if (closed || bill.isPaid) ...[
            const SizedBox(height: 12),
            PillButton(
              primary: !bill.isPaid,
              color: bill.isPaid ? AppColors.success : AppColors.primary,
              icon: bill.isPaid ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
              label: bill.isPaid ? 'Paga — desfazer' : 'Marcar fatura de ${dateFmt.format(bill.dueDate)} como paga',
              onTap: () {
                final notifier = ref.read(paymentCardProvider.notifier);
                if (bill.isPaid) {
                  notifier.unmarkBillPaid(bill.card.id, bill.year, bill.month);
                } else {
                  notifier.markBillPaid(bill.card.id, bill.year, bill.month, amount: bill.total);
                }
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _DaySelector extends StatelessWidget {
  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  const _DaySelector({required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: () async {
            final picked = await showDialog<int>(
              context: context,
              builder: (ctx) => _DayPickerDialog(initial: value),
            );
            if (picked != null) onChanged(picked);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.surfaceBorder),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Dia $value', style: const TextStyle(color: AppColors.textPrimary, fontSize: 14)),
                const Icon(Icons.expand_more, color: AppColors.textMuted, size: 18),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DayPickerDialog extends StatefulWidget {
  final int initial;
  const _DayPickerDialog({required this.initial});

  @override
  State<_DayPickerDialog> createState() => _DayPickerDialogState();
}

class _DayPickerDialogState extends State<_DayPickerDialog> {
  late int _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.initial;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text('Selecionar dia', style: TextStyle(color: AppColors.textPrimary, fontSize: 15)),
      content: SizedBox(
        width: 260,
        height: 200,
        child: GridView.builder(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
          ),
          itemCount: 31,
          itemBuilder: (context, i) {
            final day = i + 1;
            final isSelected = day == _selected;
            return GestureDetector(
              onTap: () => setState(() => _selected = day),
              child: Container(
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.primary : AppColors.surfaceLight,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Center(
                  child: Text(
                    '$day',
                    style: TextStyle(
                      color: isSelected ? Colors.white : AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        ElevatedButton(onPressed: () => Navigator.pop(context, _selected), child: const Text('Confirmar')),
      ],
    );
  }
}

Color _hexColor(String hex) {
  try {
    return Color(int.parse(hex.replaceFirst('#', '0xFF')));
  } catch (_) {
    return AppColors.primary;
  }
}
