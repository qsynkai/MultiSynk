import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../theme/app_theme.dart';
import '../models/fixed_expense.dart';
import '../widgets/ui.dart';
import '../providers/finance_provider.dart';
import '../providers/fixed_expense_provider.dart';
import '../providers/payment_card_provider.dart';
import '../providers/fiorino_provider.dart';
import '../providers/studio_provider.dart';
import '../providers/store_provider.dart';
import '../models/receivable.dart';
import '../logic/budget.dart';
import '../logic/money.dart';
import '../logic/card_bills.dart';

class PlanningScreen extends ConsumerStatefulWidget {
  const PlanningScreen({super.key});

  @override
  ConsumerState<PlanningScreen> createState() => _PlanningScreenState();
}

class _PlanningScreenState extends ConsumerState<PlanningScreen> {
  late DateTime _selectedMonth;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month);
  }

  void _prevMonth() => setState(() => _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month - 1));
  void _nextMonth() => setState(() => _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month + 1));

  bool get _isFuture {
    final now = DateTime.now();
    return _selectedMonth.year > now.year ||
        (_selectedMonth.year == now.year && _selectedMonth.month > now.month);
  }

  bool get _isPast {
    final now = DateTime.now();
    return _selectedMonth.year < now.year ||
        (_selectedMonth.year == now.year && _selectedMonth.month < now.month);
  }

  @override
  Widget build(BuildContext context) {
    final finance = ref.watch(financeProvider);
    final fixedState = ref.watch(fixedExpenseProvider);
    final cardState = ref.watch(paymentCardProvider);
    final fiorino = ref.watch(fiorinoProvider);
    final studio = ref.watch(studioProvider);
    final fmt = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

    final year = _selectedMonth.year;
    final month = _selectedMonth.month;


    // Receivables for selected month
    final monthReceivables = finance.receivables
        .where((r) => r.expectedDate.year == year && r.expectedDate.month == month)
        .toList();

    // Paid fixed expense IDs for selected month
    final paidFixedIds = fixedState.paidIds(year, month);

    // Budget calculation for selected month
    final refDate = DateTime(year, month, 15);
    final budget = computeBudget(
      now: refDate,
      transactions: finance.transactions,
      receivables: finance.receivables,
      personalFixed: fixedState.personalExpenses,
      paidFixedExpenseIds: paidFixedIds,
      fiorinoMonthAvailable: _isFuture || _isPast ? 0 : fiorino.monthAvailableReceived - fixedState.fiorinoTotal,
      studioMonthProlabore: _isFuture || _isPast ? 0 : studio.monthProlabore + ref.watch(storeMonthProvider).withdrawal,
      includeOverdueReceivables: !_isFuture && !_isPast,
      cards: ref.watch(paymentCardProvider).cards,
      billPayments: ref.watch(paymentCardProvider).billPayments,
    );

    final monthLabel = DateFormat('MMMM yyyy', 'pt_BR').format(_selectedMonth);
    final isCurrentMonth = !_isFuture && !_isPast;

    final (String stateLabel, Tone stateTone) =
        isCurrentMonth ? ('Mês atual', Tone.accent) : _isFuture ? ('Planejado', Tone.info) : ('Histórico', Tone.neutral);
    final income = budget.monthIncome + budget.receivablesDue;

    void toggleFixed(String id, bool paid) {
      final n = ref.read(fixedExpenseProvider.notifier);
      paid ? n.unmarkPaid(id, year, month) : n.markPaid(id, year, month);
    }

    Widget fixedRow(FixedExpense fe) {
      final paid = fixedState.isPaid(fe.id, year, month);
      return _PlanRow(
        badge: _DayBadge(day: fe.dueDay, done: paid),
        title: fe.description,
        detail: paid ? 'Paga' : 'Vence dia ${fe.dueDay}${fe.isOnCard ? ' · no cartão' : ''}',
        detailColor: paid ? AppColors.success : null,
        amount: fmt.format(fe.amount),
        done: paid,
        onTap: () => toggleFixed(fe.id, paid),
      );
    }

    final personalPaid = fixedState.personalExpenses.where((fe) => fixedState.isPaid(fe.id, year, month)).length;
    final studioPaid = fixedState.studioExpenses.where((fe) => fixedState.isPaid(fe.id, year, month)).length;
    final bills = [for (final c in cardState.cards) cardBill(c, finance.transactions, cardState.billPayments, year, month)];
    final billsPaid = bills.where((b) => b.isPaid).length;
    final receivedCount = monthReceivables.where((r) => r.status == ReceivableStatus.received).length;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            const ScreenHeader(title: 'Planejar', subtitle: 'O mês inteiro de contas, recebimentos e faturas'),

            // ── Month navigator ──────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.lg, AppSpace.gutter, 0),
              child: Panel(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Mês anterior',
                      onPressed: _prevMonth,
                      icon: const Icon(Icons.chevron_left_rounded, color: AppColors.textSecondary),
                    ),
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(AppRadius.control),
                        onTap: () {
                          final now = DateTime.now();
                          setState(() => _selectedMonth = DateTime(now.year, now.month));
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(
                            children: [
                              Text(monthLabel[0].toUpperCase() + monthLabel.substring(1),
                                  textAlign: TextAlign.center, style: AppText.title(size: 18)),
                              const SizedBox(height: 4),
                              StatusChip(label: stateLabel, tone: stateTone),
                            ],
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Próximo mês',
                      onPressed: _nextMonth,
                      icon: const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
            ),

            // ── Summary ──────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.md, AppSpace.gutter, 0),
              child: StatRow(stats: [
                StatTile(label: 'Receita', value: fmt.format(income), color: AppColors.success),
                StatTile(label: 'Gastos', value: fmt.format(budget.monthExpenses)),
                StatTile(
                  label: 'Saldo',
                  value: '${budget.available < 0 ? '−' : ''}${fmt.format(budget.available.abs())}',
                  color: budget.available >= 0 ? AppColors.primaryLight : AppColors.danger,
                  caption: _isFuture ? 'projetado' : null,
                ),
              ]),
            ),

            // ── Fixas ────────────────────────────────────────────────
            _PlanSection(
              icon: Icons.repeat_rounded,
              iconColor: AppColors.warning,
              title: 'Despesas fixas',
              progress: fixedState.personalExpenses.isEmpty ? null : personalPaid / fixedState.personalExpenses.length,
              subtitle: fixedState.personalExpenses.isEmpty
                  ? 'Nenhuma cadastrada'
                  : '$personalPaid de ${fixedState.personalExpenses.length} pagas · toque para marcar',
              children: [for (final fe in fixedState.personalExpenses..sort((a, b) => a.dueDay.compareTo(b.dueDay))) fixedRow(fe)],
            ),

            // ── A receber ────────────────────────────────────────────
            _PlanSection(
              icon: Icons.south_west_rounded,
              iconColor: AppColors.accent,
              title: 'A receber',
              progress: monthReceivables.isEmpty ? null : receivedCount / monthReceivables.length,
              subtitle: monthReceivables.isEmpty
                  ? (_isFuture ? 'Planeje uma receita futura' : 'Nada previsto para este mês')
                  : '$receivedCount de ${monthReceivables.length} recebidos',
              action: _isFuture
                  ? PillButton(
                      label: 'Adicionar',
                      icon: Icons.add_rounded,
                      primary: false,
                      color: AppColors.accent,
                      onTap: () => _showAddReceivable(context, year, month),
                    )
                  : null,
              children: [
                for (final r in monthReceivables)
                  Builder(builder: (_) {
                    final received = r.status == ReceivableStatus.received;
                    return _PlanRow(
                      badge: DateTile(date: r.expectedDate, tone: received ? Tone.good : Tone.neutral),
                      title: r.description,
                      detail: received ? 'Recebido' : 'Previsto',
                      detailColor: received ? AppColors.success : null,
                      amount: fmt.format(r.expectedAmount),
                      amountColor: AppColors.accent,
                      done: received,
                      onTap: received
                          ? () => ref.read(financeProvider.notifier).unmarkReceivableReceived(r)
                          : () => _confirmMarkReceived(context, r),
                    );
                  }),
              ],
            ),

            // ── Faturas ──────────────────────────────────────────────
            if (cardState.cards.isNotEmpty)
              _PlanSection(
                icon: Icons.credit_card_rounded,
                iconColor: AppColors.primaryLight,
                title: 'Faturas de cartão',
                progress: bills.isEmpty ? null : billsPaid / bills.length,
                subtitle: '$billsPaid de ${bills.length} pagas · vencendo neste mês',
                children: [
                  for (final bill in bills)
                    _PlanRow(
                      badge: DateTile(date: bill.dueDate, tone: bill.isPaid ? Tone.good : Tone.neutral),
                      title: bill.card.lastFour != null ? '${bill.card.name} •• ${bill.card.lastFour}' : bill.card.name,
                      detail: bill.isPaid
                          ? 'Paga'
                          : bill.total <= 0
                              ? 'Sem compras'
                              : 'Fecha ${DateFormat('dd/MM').format(bill.closingDate)}',
                      detailColor: bill.isPaid ? AppColors.success : null,
                      amount: fmt.format(bill.total),
                      done: bill.isPaid,
                      onTap: bill.total > 0
                          ? () {
                              final n = ref.read(paymentCardProvider.notifier);
                              bill.isPaid
                                  ? n.unmarkBillPaid(bill.card.id, year, month)
                                  : n.markBillPaid(bill.card.id, year, month, amount: bill.total);
                            }
                          : null,
                    ),
                ],
              ),

            // ── Fixas do Studio ──────────────────────────────────────
            if (fixedState.studioExpenses.isNotEmpty)
              _PlanSection(
                icon: Icons.spa_rounded,
                iconColor: const Color(0xFFE38BB0),
                title: 'Fixas do Studio',
                progress: studioPaid / fixedState.studioExpenses.length,
                subtitle: '$studioPaid de ${fixedState.studioExpenses.length} pagas',
                children: [for (final fe in fixedState.studioExpenses) fixedRow(fe)],
              ),

            // ── Próximos meses ───────────────────────────────────────
            const Padding(
              padding: EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.sm, AppSpace.gutter, 0),
              child: GroupLabel('Próximos meses', trailing: 'toque para abrir'),
            ),
            SizedBox(
              height: 118,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
                scrollDirection: Axis.horizontal,
                itemCount: 6,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (ctx, i) {
                  final m = DateTime(_selectedMonth.year, _selectedMonth.month + i + 1);
                  final mb = computeBudget(
                    now: DateTime(m.year, m.month, 15),
                    transactions: finance.transactions,
                    receivables: finance.receivables,
                    personalFixed: fixedState.personalExpenses,
                    paidFixedExpenseIds: fixedState.paidIds(m.year, m.month),
                    includeOverdueReceivables: false,
                    cards: ref.watch(paymentCardProvider).cards,
                    billPayments: ref.watch(paymentCardProvider).billPayments,
                  );
                  final inc = mb.monthIncome + mb.receivablesDue;
                  final out = mb.monthExpenses + mb.pendingBills;
                  final left = mb.available;
                  final label = DateFormat('MMM yy', 'pt_BR').format(m).replaceAll('.', '');
                  return SizedBox(
                    width: 132,
                    child: Panel(
                      onTap: () => setState(() => _selectedMonth = m),
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(label.toUpperCase(), style: AppText.label(color: AppColors.textSecondary)),
                          const SizedBox(height: 6),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text('${left < 0 ? '−' : '+'}${fmt.format(left.abs())}',
                                style: AppText.money(15, color: left < 0 ? AppColors.danger : AppColors.textPrimary)),
                          ),
                          const Spacer(),
                          // Share of the month already committed (fixas + gastos lançados).
                          ProgressLine(
                            value: inc > 0 ? out / inc : (out > 0 ? 1 : 0),
                            color: inc > 0 && out / inc > 0.9 ? AppColors.danger : AppColors.committed,
                          ),
                          const SizedBox(height: 4),
                          Text('${fmt.format(out)} comprometido',
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.body(size: 10.5, color: AppColors.textMuted)),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmMarkReceived(BuildContext context, Receivable r) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Confirmar recebimento', style: TextStyle(color: AppColors.textPrimary, fontSize: 16)),
        content: Text(
          'Marcar "${r.description}" como recebido?\n\nUma receita de ${NumberFormat.currency(locale: "pt_BR", symbol: "R\$").format(r.expectedAmount)} será lançada automaticamente em Finanças.',
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              ref.read(financeProvider.notifier).markReceivableReceived(r);
            },
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
  }

  void _showAddReceivable(BuildContext context, int year, int month) {
    final descCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final initialDate = DateTime(year, month, 15);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Receita prevista — ${DateFormat('MMMM yyyy', 'pt_BR').format(DateTime(year, month))}',
                style: AppText.title(size: 17),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: descCtrl,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: const InputDecoration(labelText: 'Descrição', hintText: 'ex: Salário, Freela, Aluguel'),
                autofocus: true,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amountCtrl,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: const InputDecoration(labelText: 'Valor esperado (R\$)'),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  final amount = parseMoney(amountCtrl.text);
                  if (descCtrl.text.isEmpty || amount == null) return;
                  ref.read(financeProvider.notifier).addReceivable(Receivable(
                    id: const Uuid().v4(),
                    description: descCtrl.text,
                    expectedAmount: amount,
                    expectedDate: initialDate,
                  ));
                  Navigator.pop(ctx);
                },
                style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                child: const Text('Salvar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Widgets internos ────────────────────────────────────────────────────────

/// One planning section: header with progress, then flat rows inside a panel.
class _PlanSection extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final double? progress;
  final Widget? action;
  final List<Widget> children;

  const _PlanSection({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.children,
    this.progress,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.md, AppSpace.gutter, 0),
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PanelHeader(icon: icon, iconColor: iconColor, title: title, subtitle: subtitle, trailing: action),
            if (progress != null) ...[
              const SizedBox(height: AppSpace.md),
              ProgressLine(value: progress!, color: AppColors.success),
            ],
            if (children.isNotEmpty) const SizedBox(height: AppSpace.xs),
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// Planning row: badge (day / date), title, status, amount and a done check.
class _PlanRow extends StatelessWidget {
  final Widget badge;
  final String title;
  final String detail;
  final Color? detailColor;
  final String amount;
  final Color? amountColor;
  final bool done;
  final VoidCallback? onTap;

  const _PlanRow({
    required this.badge,
    required this.title,
    required this.detail,
    required this.amount,
    required this.done,
    this.detailColor,
    this.amountColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListRow(
      onTap: onTap,
      leading: badge,
      title: title,
      muted: done,
      detail: detail,
      detailColor: detailColor,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(amount, style: AppText.figure(size: 14, color: done ? AppColors.textMuted : (amountColor ?? AppColors.textPrimary))),
          const SizedBox(width: AppSpace.sm),
          Icon(
            done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
            size: 20,
            color: done ? AppColors.success : (onTap == null ? AppColors.surfaceBorder : AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

/// "DIA 10" badge for fixed expenses.
class _DayBadge extends StatelessWidget {
  final int day;
  final bool done;
  const _DayBadge({required this.day, required this.done});

  @override
  Widget build(BuildContext context) {
    final c = done ? AppColors.success : AppColors.textPrimary;
    return Container(
      width: 46,
      padding: const EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(
        color: done ? AppColors.success.withOpacity(0.12) : AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(AppRadius.tile),
        border: Border.all(color: done ? AppColors.success.withOpacity(0.4) : AppColors.surfaceBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('DIA', style: AppText.label(size: 8.5, color: done ? AppColors.success : AppColors.textMuted)),
          Text('$day', style: AppText.money(17, color: c, weight: FontWeight.w700)),
        ],
      ),
    );
  }
}
