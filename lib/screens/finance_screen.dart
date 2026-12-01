import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../theme/app_theme.dart';
import '../widgets/savings_nudge.dart';
import '../logic/budget.dart';
import '../widgets/ui.dart';
import '../providers/finance_provider.dart';
import '../providers/payment_card_provider.dart';
import '../models/transaction.dart';
import '../models/payment_card.dart';
import '../models/receivable.dart';
import '../models/fixed_expense.dart';
import '../providers/fixed_expense_provider.dart';
import '../widgets/payment_method_selector.dart';
import '../logic/money.dart';

class FinanceScreen extends ConsumerStatefulWidget {
  const FinanceScreen({super.key});

  @override
  ConsumerState<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends ConsumerState<FinanceScreen> with SingleTickerProviderStateMixin {
  late TabController _tab;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final finance = ref.watch(financeProvider);
    final fmt = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

    final now = DateTime.now();
    var monthIn = 0.0, monthOut = 0.0;
    for (final t in finance.transactions) {
      if (t.date.year != now.year || t.date.month != now.month) continue;
      if (isCardRefund(t)) {
        monthOut -= t.amount;
      } else if (t.type == TransactionType.income) {
        monthIn += t.amount;
      } else if (isHouseholdExpense(t)) {
        monthOut += t.amount;
      }
    }
    final balance = monthIn - monthOut;
    final monthName = DateFormat('MMMM', 'pt_BR').format(now);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            ScreenHeader(
              title: 'Finanças',
              subtitle: '${monthName[0].toUpperCase()}${monthName.substring(1)} · lançamentos, a receber e fixas',
              action: PillButton(label: 'Novo', icon: Icons.add_rounded, onTap: () => _showAddSheet(context)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.lg, AppSpace.gutter, 0),
              child: StatRow(stats: [
                StatTile(label: 'Entradas', value: fmt.format(monthIn), color: AppColors.success),
                StatTile(label: 'Saídas', value: fmt.format(monthOut)),
                StatTile(
                  label: 'Saldo do mês',
                  value: '${balance < 0 ? '−' : ''}${fmt.format(balance.abs())}',
                  color: balance < 0 ? AppColors.danger : AppColors.primaryLight,
                ),
              ]),
            ),
            const SizedBox(height: AppSpace.md),
            SegmentedTabs(controller: _tab, labels: const ['Lançamentos', 'A receber', 'Fixas']),
            const SizedBox(height: AppSpace.sm),
            Expanded(
              child: TabBarView(
                controller: _tab,
                children: [
                  _TransactionsTab(finance: finance, fmt: fmt),
                  _ReceivablesTab(finance: finance, fmt: fmt),
                  const _FixedExpensesTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddSheet(BuildContext context) {
    bool isExpense = true;
    final descCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    PaymentMethod? paymentMethod;
    PaymentCard? selectedCard;
    int installments = 1;
    DateTime date = DateTime.now();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        final cards = ref.read(paymentCardProvider).cards;
        return StatefulBuilder(
          builder: (ctx, setState) => SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SheetTitle('Novo lançamento'),
                SegmentedChoice<bool>(
                  selected: isExpense,
                  options: const [
                    (true, 'Despesa', Icons.north_east_rounded, AppColors.danger),
                    (false, 'Receita', Icons.south_west_rounded, AppColors.success),
                  ],
                  onChanged: (v) => setState(() {
                    isExpense = v;
                    if (!v) {
                      paymentMethod = null;
                      selectedCard = null;
                    }
                  }),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: const InputDecoration(labelText: 'Descrição'),
                  autofocus: true,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountCtrl,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: const InputDecoration(labelText: 'Valor (R\$)', hintText: '0,00'),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                ),
                const SizedBox(height: 12),
                _DateField(date: date, onChanged: (d) => setState(() => date = d)),
                if (isExpense) ...[
                  const SizedBox(height: 16),
                  PaymentMethodSelector(
                    selectedMethod: paymentMethod,
                    selectedCard: selectedCard,
                    cards: cards,
                    installments: installments,
                    onMethodChanged: (m) => setState(() { paymentMethod = m; if (m != PaymentMethod.credit) selectedCard = null; }),
                    onCardChanged: (c) => setState(() => selectedCard = c),
                    onInstallmentsChanged: (v) => setState(() => installments = v),
                  ),
                ],
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () {
                    final amount = parseMoney(amountCtrl.text);
                    if (descCtrl.text.trim().isEmpty || amount == null) return;
                    final onCredit = isExpense && paymentMethod == PaymentMethod.credit;
                    if (onCredit && selectedCard == null && cards.isNotEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Escolha o cartão para o gasto entrar na fatura certa.')),
                      );
                      return;
                    }
                    // Installments only exist on credit: a PIX left at "3x" must not be split.
                    final count = onCredit && installments > 1 ? installments : 1;
                    final groupId = count > 1 ? const Uuid().v4() : null;
                    final parts = splitInstallments(amount, count);
                    final now = date;
                    ref.read(financeProvider.notifier).addTransactions([
                      for (int i = 0; i < count; i++)
                        Transaction(
                          id: const Uuid().v4(),
                          description: count > 1
                              ? '${descCtrl.text.trim()} (${i + 1}/$count)'
                              : descCtrl.text.trim(),
                          amount: parts[i],
                          type: isExpense ? TransactionType.expense : TransactionType.income,
                          date: addMonthsClamped(now, i),
                          paymentMethod: paymentMethod,
                          cardId: selectedCard?.id,
                          installments: count,
                          installmentNumber: i + 1,
                          installmentGroupId: groupId,
                        ),
                    ]);
                    Navigator.pop(ctx);
                    // Money came in: say how much goes to the savings box now.
                    if (!isExpense) showSavingsNudge(context, ref);
                  },
                  style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  child: Text(paymentMethod == PaymentMethod.credit && installments > 1 ? 'Salvar ($installments parcelas)' : 'Salvar'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _TransactionsTab extends ConsumerWidget {
  final FinanceState finance;
  final NumberFormat fmt;

  const _TransactionsTab({required this.finance, required this.fmt});

  static String _method(Transaction t, Map<String, String> cardNames) {
    final parts = <String>[
      switch (t.paymentMethod) {
        PaymentMethod.credit => 'Crédito',
        PaymentMethod.debit => 'Débito',
        PaymentMethod.pix => 'PIX',
        PaymentMethod.cash => 'Dinheiro',
        null => t.type == TransactionType.income ? 'Entrada' : 'Saída',
      },
      if (t.cardId != null && cardNames[t.cardId] != null) cardNames[t.cardId]!,
      if (t.isInstallment) 'parcela ${t.installmentNumber}/${t.installments}',
      if (t.studioEntryId != null) 'Studio',
      if (t.vehicleId == 'fiorino-001') 'Fiorino',
    ];
    return parts.join(' · ');
  }

  static IconData _icon(Transaction t) {
    if (t.type == TransactionType.income) return t.cardId != null ? Icons.undo_rounded : Icons.south_west_rounded;
    if (t.vehicleId != null) return Icons.directions_car_rounded;
    return switch (t.paymentMethod) {
      PaymentMethod.credit => Icons.credit_card_rounded,
      PaymentMethod.debit => Icons.payment_rounded,
      PaymentMethod.pix => Icons.bolt_rounded,
      PaymentMethod.cash => Icons.payments_outlined,
      null => Icons.north_east_rounded,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (finance.transactions.isEmpty) {
      return const EmptyState(
        icon: Icons.receipt_long_outlined,
        title: 'Nenhum lançamento ainda',
        hint: 'Toque em Novo para registrar um gasto ou uma receita.',
      );
    }
    final cardNames = {for (final c in ref.watch(paymentCardProvider).cards) c.id: c.name};
    final now = DateTime.now();

    // Group by calendar day (list already comes newest first).
    final groups = <DateTime, List<Transaction>>{};
    for (final t in finance.transactions) {
      groups.putIfAbsent(DateTime(t.date.year, t.date.month, t.date.day), () => []).add(t);
    }
    final days = groups.keys.toList();

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, 32),
      itemCount: days.length,
      itemBuilder: (context, i) {
        final day = days[i];
        final items = groups[day]!;
        final net = items.fold(0.0, (s, t) => s + (t.type == TransactionType.income ? t.amount : -t.amount));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GroupLabel(
              dayGroupLabel(day, now),
              trailing: '${net >= 0 ? '+' : '−'} ${fmt.format(net.abs())}',
              color: day.isAfter(DateTime(now.year, now.month, now.day)) ? AppColors.accent : null,
            ),
            Panel(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
              child: Column(
                children: [
                  for (var j = 0; j < items.length; j++) ...[
                    if (j > 0) const Divider(height: 1),
                    _row(context, ref, items[j], cardNames),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _row(BuildContext context, WidgetRef ref, Transaction t, Map<String, String> cardNames) {
    final isIncome = t.type == TransactionType.income;
    final future = t.date.isAfter(DateTime.now());
    return Dismissible(
      key: ValueKey(t.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        child: const Icon(Icons.delete_outline_rounded, color: AppColors.danger, size: 22),
      ),
      confirmDismiss: (_) => showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Apagar lançamento?'),
          content: Text('${t.description} — ${fmt.format(t.amount)}', style: AppText.body()),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Apagar', style: TextStyle(color: AppColors.danger))),
          ],
        ),
      ),
      onDismissed: (_) => ref.read(financeProvider.notifier).deleteTransaction(t.id),
      child: ListRow(
        onTap: () => _showEditSheet(context, ref, t),
        leading: IconTile(icon: _icon(t), color: isIncome ? AppColors.success : (future ? AppColors.accent : AppColors.spent)),
        title: t.description,
        detail: future ? '${_method(t, cardNames)} · previsto' : _method(t, cardNames),
        trailing: AmountText(value: t.amount, income: isIncome, fmt: fmt, muted: future),
      ),
    );
  }

  void _showEditSheet(BuildContext context, WidgetRef ref, Transaction t) {
    final descCtrl = TextEditingController(text: t.description);
    final amountCtrl = TextEditingController(text: t.amount.toStringAsFixed(2).replaceAll('.', ','));
    final cards = ref.read(paymentCardProvider).cards;
    final isExpense = t.type == TransactionType.expense;
    PaymentMethod? paymentMethod = t.paymentMethod;
    PaymentCard? selectedCard;
    for (final c in cards) {
      if (c.id == t.cardId) selectedCard = c;
    }
    DateTime date = t.date;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Editar lançamento', style: AppText.title(size: 17)),
                  IconButton(
                    icon: const Icon(Icons.delete_rounded, color: AppColors.danger, size: 22),
                    onPressed: () {
                      Navigator.pop(ctx);
                      showDialog(
                        context: context,
                        builder: (dlg) => AlertDialog(
                          backgroundColor: AppColors.surface,
                          title: const Text('Apagar lançamento?', style: TextStyle(color: AppColors.textPrimary)),
                          content: Text('${t.description} — ${fmt.format(t.amount)}', style: const TextStyle(color: AppColors.textSecondary)),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(dlg), child: const Text('Cancelar')),
                            TextButton(
                              onPressed: () {
                                Navigator.pop(dlg);
                                ref.read(financeProvider.notifier).deleteTransaction(t.id);
                              },
                              child: const Text('Apagar', style: TextStyle(color: AppColors.danger)),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: descCtrl,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: const InputDecoration(labelText: 'Descrição'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amountCtrl,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: const InputDecoration(labelText: 'Valor (R\$)'),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
              const SizedBox(height: 12),
              _DateField(date: date, onChanged: (d) => setS(() => date = d)),
              if (t.isInstallment) ...[
                const SizedBox(height: 8),
                Text(
                  'Parcela ${t.installmentNumber}/${t.installments} — a alteração vale só para esta parcela.',
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
              ],
              if (isExpense && t.studioEntryId == null) ...[
                const SizedBox(height: 16),
                PaymentMethodSelector(
                  selectedMethod: paymentMethod,
                  selectedCard: selectedCard,
                  cards: cards,
                  installments: 1,
                  showInstallments: false,
                  onMethodChanged: (m) => setS(() {
                    paymentMethod = m;
                    if (m != PaymentMethod.credit) selectedCard = null;
                  }),
                  onCardChanged: (c) => setS(() => selectedCard = c),
                  onInstallmentsChanged: (_) {},
                ),
              ],
              if (t.studioEntryId != null) ...[
                const SizedBox(height: 8),
                const Text('Lançamento do Studio — edite pela tela do Studio.', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
              ],
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () {
                  final amount = parseMoney(amountCtrl.text);
                  if (descCtrl.text.trim().isEmpty || amount == null) return;
                  if (paymentMethod == PaymentMethod.credit && selectedCard == null && cards.isNotEmpty) return;
                  final keepPayment = !isExpense || t.studioEntryId != null;
                  ref.read(financeProvider.notifier).updateTransaction(Transaction(
                    id: t.id,
                    description: descCtrl.text.trim(),
                    amount: amount,
                    type: t.type,
                    date: date,
                    category: t.category,
                    vehicleId: t.vehicleId,
                    paymentMethod: keepPayment ? t.paymentMethod : paymentMethod,
                    cardId: keepPayment ? t.cardId : selectedCard?.id,
                    installments: t.installments,
                    installmentNumber: t.installmentNumber,
                    installmentGroupId: t.installmentGroupId,
                    studioEntryId: t.studioEntryId,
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
    );
  }

}

class _FixedExpensesTab extends ConsumerWidget {
  const _FixedExpensesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(fixedExpenseProvider);
    final fmt = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
    final now = DateTime.now();

    List<FixedExpense> sorted(String scope) => state.expenses.where((e) => e.scope == scope).toList()
      ..sort((a, b) {
        if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
        return a.dueDay.compareTo(b.dueDay);
      });
    final personal = sorted('personal');
    final studio = sorted('studio');
    final fiorinoFixed = sorted('fiorino');
    final active = state.expenses.where((e) => e.isActive).toList();
    final total = active.fold(0.0, (s, e) => s + e.amount);
    final paid = active.where((e) => state.isPaid(e.id, now.year, now.month)).fold(0.0, (s, e) => s + e.amount);
    final paidCount = active.where((e) => state.isPaid(e.id, now.year, now.month)).length;

    Widget group(String label, List<FixedExpense> items) {
      if (items.isEmpty) return const SizedBox.shrink();
      final t = items.where((e) => e.isActive).fold(0.0, (s, e) => s + e.amount);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GroupLabel(label, trailing: '${fmt.format(t)}/mês'),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Column(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _FixedTile(expense: items[i], fmt: fmt, ref: ref, isPaidThisMonth: state.isPaid(items[i].id, now.year, now.month)),
                ],
              ],
            ),
          ),
        ],
      );
    }

    if (state.expenses.isEmpty) {
      return Column(
        children: [
          const Expanded(
            child: EmptyState(
              icon: Icons.repeat_rounded,
              title: 'Nenhuma despesa fixa ainda',
              hint: 'Aluguel, internet, energia, escola: cadastre uma vez e o app projeta todos os meses.',
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 32),
            child: PillButton(label: 'Nova despesa fixa', icon: Icons.add_rounded, onTap: () => _showAddSheet(context, ref)),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.sm, AppSpace.gutter, 32),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('PAGO ESTE MÊS', style: AppText.label()),
                  const SizedBox(height: 2),
                  Text.rich(TextSpan(children: [
                    TextSpan(text: fmt.format(paid), style: AppText.money(20, color: AppColors.success)),
                    TextSpan(text: '  de ${fmt.format(total)}', style: AppText.body(size: 13, color: AppColors.textMuted)),
                  ])),
                ],
              ),
            ),
            PillButton(label: 'Nova', icon: Icons.add_rounded, primary: false, onTap: () => _showAddSheet(context, ref)),
          ],
        ),
        const SizedBox(height: AppSpace.sm),
        ProgressLine(value: total > 0 ? paid / total : 0, color: AppColors.success),
        const SizedBox(height: 4),
        Text('$paidCount de ${active.length} ${active.length == 1 ? 'conta paga' : 'contas pagas'} · toque no dia para marcar',
            style: AppText.body(size: 11.5, color: AppColors.textMuted)),
        group('Casa / Pessoal', personal),
        group('Studio', studio),
        group('Fiorino', fiorinoFixed),
      ],
    );
  }

  void _showAddSheet(BuildContext context, WidgetRef ref) => showFixedExpenseSheet(context, ref);
}

/// Add (existing == null) or edit a fixed expense.
void showFixedExpenseSheet(BuildContext context, WidgetRef ref, {FixedExpense? existing, String? initialScope}) {
  final descCtrl = TextEditingController(text: existing?.description ?? '');
  final amountCtrl = TextEditingController(
      text: existing == null ? '' : existing.amount.toStringAsFixed(2).replaceAll('.', ','));
  final dueCtrl = TextEditingController(text: existing == null ? '' : '${existing.dueDay}');
  final cards = ref.read(paymentCardProvider).cards;
  String scope = existing?.scope ?? initialScope ?? 'personal';
  PaymentMethod? paymentMethod = existing?.paymentMethod;
  PaymentCard? selectedCard;
  for (final c in cards) {
    if (c.id == existing?.cardId) selectedCard = c;
  }

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(existing == null ? 'Nova despesa fixa' : 'Editar despesa fixa',
                style: AppText.title(size: 17)),
            const SizedBox(height: 16),
            TextField(
              controller: descCtrl,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(labelText: 'Descrição', hintText: 'ex: Aluguel, Internet, Energia'),
              autofocus: existing == null,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amountCtrl,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(labelText: 'Valor mensal (R\$)', hintText: '0,00'),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
            ),
            const SizedBox(height: 16),
            const Text('Categoria', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final option in const [('personal', 'Casa'), ('studio', 'Studio'), ('fiorino', 'Fiorino')]) ...[
                  if (option.$1 != 'personal') const SizedBox(width: 8),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => scope = option.$1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: scope == option.$1 ? AppColors.primary.withOpacity(0.15) : AppColors.surfaceLight,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: scope == option.$1 ? AppColors.primary : Colors.transparent),
                        ),
                        child: Text(option.$2,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: scope == option.$1 ? AppColors.primary : AppColors.textMuted,
                                fontSize: 13,
                                fontWeight: FontWeight.w500)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Text('Vence todo dia', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: dueCtrl,
                    style: const TextStyle(color: AppColors.textPrimary),
                    decoration: const InputDecoration(hintText: 'ex: 5', contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
                    keyboardType: TextInputType.number,
                  ),
                ),
                const Text(' de cada mês', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
              ],
            ),
            const SizedBox(height: 16),
            PaymentMethodSelector(
              selectedMethod: paymentMethod,
              selectedCard: selectedCard,
              cards: cards,
              installments: 1,
              showInstallments: false,
              onMethodChanged: (m) => setState(() {
                paymentMethod = m;
                if (m != PaymentMethod.credit) selectedCard = null;
              }),
              onCardChanged: (c) => setState(() => selectedCard = c),
              onInstallmentsChanged: (_) {},
            ),
            if (paymentMethod == PaymentMethod.credit && selectedCard != null)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Paga no cartão: entra na fatura quando aplicada no mês.',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
              ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () {
                final amount = parseMoney(amountCtrl.text);
                final dueDay = int.tryParse(dueCtrl.text.trim());
                if (descCtrl.text.trim().isEmpty || amount == null) return;
                if (dueDay == null || dueDay < 1 || dueDay > 31) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Informe o dia de vencimento (1 a 31).')),
                  );
                  return;
                }
                final onCard = paymentMethod == PaymentMethod.credit && selectedCard != null;
                final expense = FixedExpense(
                  id: existing?.id ?? const Uuid().v4(),
                  description: descCtrl.text.trim(),
                  amount: amount,
                  category: existing?.category ?? '',
                  scope: scope,
                  isActive: existing?.isActive ?? true,
                  dueDay: dueDay,
                  paymentMethod: paymentMethod == PaymentMethod.credit && !onCard ? null : paymentMethod,
                  cardId: onCard ? selectedCard!.id : null,
                );
                final notifier = ref.read(fixedExpenseProvider.notifier);
                existing == null ? notifier.add(expense) : notifier.update(expense);
                Navigator.pop(ctx);
              },
              style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              child: Text(existing == null ? 'Salvar' : 'Salvar alterações'),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Date picker row used by the transaction sheets.
class _DateField extends StatelessWidget {
  final DateTime date;
  final ValueChanged<DateTime> onChanged;
  const _DateField({required this.date, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: date,
          firstDate: DateTime(2020),
          lastDate: DateTime(2100),
        );
        if (picked != null) {
          // Keep the time of day so ordering inside the day is stable.
          onChanged(DateTime(picked.year, picked.month, picked.day, date.hour, date.minute));
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.surfaceLight,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.surfaceBorder),
        ),
        child: Row(
          children: [
            const Icon(Icons.event_rounded, color: AppColors.textMuted, size: 18),
            const SizedBox(width: 10),
            Text('Data: ${DateFormat("EEE, dd/MM/yyyy", 'pt_BR').format(date)}',
                style: const TextStyle(color: AppColors.textPrimary, fontSize: 14)),
            const Spacer(),
            const Icon(Icons.expand_more, color: AppColors.textMuted, size: 18),
          ],
        ),
      ),
    );
  }
}

class _FixedTile extends StatelessWidget {
  final FixedExpense expense;
  final NumberFormat fmt;
  final WidgetRef ref;
  final bool isPaidThisMonth;
  const _FixedTile({required this.expense, required this.fmt, required this.ref, required this.isPaidThisMonth});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final days = expense.dueDay.clamp(1, DateTime(now.year, now.month + 1, 0).day) - now.day;
    final tone = !expense.isActive
        ? Tone.neutral
        : isPaidThisMonth
            ? Tone.good
            : days < 0
                ? Tone.bad
                : days <= 3
                    ? Tone.warn
                    : Tone.neutral;
    final c = toneColor(tone);
    final status = !expense.isActive
        ? 'Pausada'
        : isPaidThisMonth
            ? 'Paga este mês'
            : days < 0
                ? 'Venceu há ${-days} dia${days == -1 ? '' : 's'}'
                : days == 0
                    ? 'Vence hoje'
                    : 'Vence em $days dia${days == 1 ? '' : 's'}';

    void togglePaid() {
      if (!expense.isActive) return;
      final n = ref.read(fixedExpenseProvider.notifier);
      isPaidThisMonth ? n.unmarkPaid(expense.id, now.year, now.month) : n.markPaid(expense.id, now.year, now.month);
    }

    return ListRow(
      onTap: () => showFixedExpenseSheet(context, ref, existing: expense),
      muted: !expense.isActive,
      leading: Tooltip(
        message: isPaidThisMonth ? 'Desmarcar pagamento' : 'Marcar como paga',
        child: InkWell(
          onTap: togglePaid,
          borderRadius: BorderRadius.circular(AppRadius.tile),
          child: Container(
            width: 46,
            padding: const EdgeInsets.symmetric(vertical: 5),
            decoration: BoxDecoration(
              color: tone == Tone.neutral ? AppColors.surfaceLight : c.withOpacity(0.13),
              borderRadius: BorderRadius.circular(AppRadius.tile),
              border: Border.all(color: tone == Tone.neutral ? AppColors.surfaceBorder : c.withOpacity(0.4)),
            ),
            child: isPaidThisMonth
                ? Icon(Icons.check_rounded, color: c, size: 24)
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('DIA', style: AppText.label(size: 8.5, color: tone == Tone.neutral ? AppColors.textMuted : c)),
                      Text('${expense.dueDay}',
                          style: AppText.money(17, color: tone == Tone.neutral ? AppColors.textPrimary : c, weight: FontWeight.w700)),
                    ],
                  ),
          ),
        ),
      ),
      title: expense.description,
      detail: [status, if (expense.isOnCard) 'no cartão'].join(' · '),
      detailColor: tone == Tone.neutral ? null : c,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(fmt.format(expense.amount),
              style: AppText.figure(size: 14, color: expense.isActive && !isPaidThisMonth ? AppColors.textPrimary : AppColors.textMuted)),
          PopupMenuButton<String>(
            tooltip: 'Opções',
            icon: const Icon(Icons.more_vert_rounded, size: 18, color: AppColors.textMuted),
            color: AppColors.surfaceLight,
            onSelected: (v) {
              switch (v) {
                case 'paid':
                  togglePaid();
                case 'edit':
                  showFixedExpenseSheet(context, ref, existing: expense);
                case 'pause':
                  ref.read(fixedExpenseProvider.notifier).toggle(expense.id);
                case 'delete':
                  showDialog(
                    context: context,
                    builder: (dlg) => AlertDialog(
                      title: const Text('Apagar despesa fixa?'),
                      content: Text('${expense.description} — ${fmt.format(expense.amount)}', style: AppText.body()),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(dlg), child: const Text('Cancelar')),
                        TextButton(
                          onPressed: () {
                            Navigator.pop(dlg);
                            ref.read(fixedExpenseProvider.notifier).delete(expense.id);
                          },
                          child: const Text('Apagar', style: TextStyle(color: AppColors.danger)),
                        ),
                      ],
                    ),
                  );
              }
            },
            itemBuilder: (_) => [
              if (expense.isActive)
                PopupMenuItem(value: 'paid', child: Text(isPaidThisMonth ? 'Desmarcar pagamento' : 'Marcar como paga')),
              const PopupMenuItem(value: 'edit', child: Text('Editar')),
              PopupMenuItem(value: 'pause', child: Text(expense.isActive ? 'Pausar' : 'Reativar')),
              const PopupMenuItem(value: 'delete', child: Text('Apagar', style: TextStyle(color: AppColors.danger))),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReceivablesTab extends ConsumerWidget {
  final FinanceState finance;
  final NumberFormat fmt;

  const _ReceivablesTab({required this.finance, required this.fmt});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final monthEnd = DateTime(now.year, now.month + 1, 0);
    final pending = finance.receivables.where((r) => r.status != ReceivableStatus.received).toList()
      ..sort((a, b) => a.expectedDate.compareTo(b.expectedDate));
    final received = finance.receivables.where((r) => r.status == ReceivableStatus.received).toList()
      ..sort((a, b) => b.expectedDate.compareTo(a.expectedDate));
    final overdue = pending.where((r) => r.expectedDate.isBefore(today)).toList();
    final thisMonth = pending.where((r) => !r.expectedDate.isBefore(today) && !r.expectedDate.isAfter(monthEnd)).toList();
    final later = pending.where((r) => r.expectedDate.isAfter(monthEnd)).toList();
    final total = pending.fold(0.0, (s, r) => s + r.amountToReceive);

    Widget group(String label, List<Receivable> items, {Color? color}) {
      if (items.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GroupLabel(label, trailing: fmt.format(items.fold(0.0, (s, r) => s + r.amountToReceive)), color: color),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Column(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _row(context, ref, items[i], today),
                ],
              ],
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.sm, AppSpace.gutter, 32),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('PENDENTE', style: AppText.label()),
                  const SizedBox(height: 2),
                  Text(fmt.format(total), style: AppText.money(20, color: AppColors.accent)),
                ],
              ),
            ),
            PillButton(
              label: 'Adicionar',
              icon: Icons.add_rounded,
              primary: false,
              color: AppColors.accent,
              onTap: () => _showAddReceivable(context, ref),
            ),
          ],
        ),
        if (finance.receivables.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 40),
            child: EmptyState(
              icon: Icons.south_west_rounded,
              title: 'Nada a receber cadastrado',
              hint: 'Cadastre salários, freelas e pagamentos que vão entrar para o app planejar o mês.',
            ),
          ),
        group('Atrasados', overdue, color: AppColors.danger),
        group('Este mês', thisMonth),
        group('Próximos meses', later),
        group('Recebidos', received.take(10).toList(), color: AppColors.success),
      ],
    );
  }

  Widget _row(BuildContext context, WidgetRef ref, Receivable r, DateTime today) {
    final received = r.status == ReceivableStatus.received;
    final d = DateTime(r.expectedDate.year, r.expectedDate.month, r.expectedDate.day);
    final days = d.difference(today).inDays;
    final tone = received ? Tone.good : days < 0 ? Tone.bad : days <= 3 ? Tone.warn : Tone.neutral;
    final detail = received
        ? 'Recebido'
        : days < 0
            ? 'Atrasado ${-days} dia${days == -1 ? '' : 's'}'
            : days == 0
                ? 'Previsto para hoje'
                : 'Em $days dia${days == 1 ? '' : 's'}';
    return ListRow(
      onTap: () => received ? _confirmUndo(context, ref, r) : _confirmReceived(context, ref, r),
      leading: DateTile(date: r.expectedDate, tone: received ? Tone.neutral : tone),
      title: r.description,
      muted: received,
      detail: detail,
      detailColor: tone == Tone.neutral ? null : toneColor(tone),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(fmt.format(r.amountToReceive),
              style: AppText.figure(size: 14, color: received ? AppColors.textMuted : AppColors.accent)),
          PopupMenuButton<String>(
            tooltip: 'Opções',
            icon: const Icon(Icons.more_vert_rounded, size: 18, color: AppColors.textMuted),
            color: AppColors.surfaceLight,
            onSelected: (v) {
              if (v == 'toggle') received ? _confirmUndo(context, ref, r) : _confirmReceived(context, ref, r);
              if (v == 'delete') _confirmDelete(context, ref, r);
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'toggle', child: Text(received ? 'Desfazer recebimento' : 'Marcar como recebido')),
              const PopupMenuItem(value: 'delete', child: Text('Apagar', style: TextStyle(color: AppColors.danger))),
            ],
          ),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context, WidgetRef ref, Receivable r) {
    final fmt = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Apagar recebimento?', style: TextStyle(color: AppColors.textPrimary, fontSize: 16)),
        content: Text(
          'Apagar "${r.description}" (${fmt.format(r.expectedAmount)})?${r.linkedTransactionId != null ? '\n\nA receita lançada automaticamente também será removida.' : ''}',
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              if (r.linkedTransactionId != null) {
                await ref.read(financeProvider.notifier).unmarkReceivableReceived(r);
              }
              ref.read(financeProvider.notifier).deleteReceivable(r.id);
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text('Apagar'),
          ),
        ],
      ),
    );
  }

  void _confirmReceived(BuildContext context, WidgetRef ref, Receivable r) {
    final fmt = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Confirmar recebimento', style: TextStyle(color: AppColors.textPrimary, fontSize: 16)),
        content: Text(
          'Marcar "${r.description}" como recebido?\n\nUma receita de ${fmt.format(r.expectedAmount)} será lançada automaticamente em Finanças.',
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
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

  void _confirmUndo(BuildContext context, WidgetRef ref, Receivable r) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Desfazer recebimento', style: TextStyle(color: AppColors.textPrimary, fontSize: 16)),
        content: Text(
          'Reverter "${r.description}" para pendente? A receita lançada automaticamente será removida.',
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              ref.read(financeProvider.notifier).unmarkReceivableReceived(r);
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text('Desfazer'),
          ),
        ],
      ),
    );
  }

  void _showAddReceivable(BuildContext context, WidgetRef ref) {
    final descCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    DateTime selectedDate = DateTime.now().add(const Duration(days: 7));

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SheetTitle('Recebimento futuro', subtitle: 'Dinheiro que vai entrar: salário, freela, aluguel'),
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
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () async {
                  final date = await showDatePicker(
                    context: ctx,
                    initialDate: selectedDate,
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                    builder: (ctx, child) => Theme(
                      data: ThemeData.dark().copyWith(colorScheme: const ColorScheme.dark(primary: AppColors.primary)),
                      child: child!,
                    ),
                  );
                  if (date != null) setState(() => selectedDate = date);
                },
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceLight,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.surfaceBorder),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.calendar_today_rounded, color: AppColors.textSecondary, size: 16),
                      const SizedBox(width: 8),
                      Text(
                        'Previsto: ${DateFormat('dd/MM/yyyy').format(selectedDate)}',
                        style: const TextStyle(color: AppColors.textPrimary, fontSize: 14),
                      ),
                    ],
                  ),
                ),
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
                    expectedDate: selectedDate,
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
