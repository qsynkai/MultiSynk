import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../theme/app_theme.dart';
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

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Finanças', style: TextStyle(color: AppColors.textPrimary, fontSize: 22, fontWeight: FontWeight.w700)),
                  GestureDetector(
                    onTap: () => _showAddSheet(context),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add, color: Colors.white, size: 16),
                          SizedBox(width: 4),
                          Text('Novo', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            Container(
              margin: const EdgeInsets.symmetric(horizontal: 20),
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.surfaceBorder, width: 0.5),
              ),
              child: TabBar(
                controller: _tab,
                indicator: BoxDecoration(
                  color: AppColors.surfaceLight,
                  borderRadius: BorderRadius.circular(9),
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                labelColor: AppColors.textPrimary,
                unselectedLabelColor: AppColors.textMuted,
                labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                tabs: const [
                  Tab(text: 'Lançamentos'),
                  Tab(text: 'A receber'),
                  Tab(text: 'Fixas'),
                ],
              ),
            ),

            const SizedBox(height: 16),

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
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        final cards = ref.read(paymentCardProvider).cards;
        return StatefulBuilder(
          builder: (ctx, setState) => SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Novo lançamento', style: TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => isExpense = true),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: isExpense ? AppColors.danger.withOpacity(0.15) : AppColors.surfaceLight,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: isExpense ? AppColors.danger : Colors.transparent),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.remove_circle_outline, color: isExpense ? AppColors.danger : AppColors.textMuted, size: 16),
                              const SizedBox(width: 6),
                              Text('Despesa', style: TextStyle(color: isExpense ? AppColors.danger : AppColors.textMuted, fontSize: 13, fontWeight: FontWeight.w500)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() { isExpense = false; paymentMethod = null; selectedCard = null; }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: !isExpense ? AppColors.success.withOpacity(0.15) : AppColors.surfaceLight,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: !isExpense ? AppColors.success : Colors.transparent),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.add_circle_outline, color: !isExpense ? AppColors.success : AppColors.textMuted, size: 16),
                              const SizedBox(width: 6),
                              Text('Receita', style: TextStyle(color: !isExpense ? AppColors.success : AppColors.textMuted, fontSize: 13, fontWeight: FontWeight.w500)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (finance.transactions.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.receipt_long_outlined, color: AppColors.textMuted, size: 48),
            SizedBox(height: 12),
            Text('Nenhum lançamento ainda', style: TextStyle(color: AppColors.textSecondary, fontSize: 14)),
            SizedBox(height: 4),
            Text('Toque em + Novo para começar', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemCount: finance.transactions.length,
      itemBuilder: (context, i) {
        final t = finance.transactions[i];
        final isIncome = t.type == TransactionType.income;
        return Dismissible(
          key: ValueKey(t.id),
          direction: DismissDirection.endToStart,
          background: Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: AppColors.danger,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 20),
            child: const Icon(Icons.delete_rounded, color: Colors.white, size: 22),
          ),
          confirmDismiss: (_) => showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              backgroundColor: AppColors.surface,
              title: const Text('Apagar lançamento?', style: TextStyle(color: AppColors.textPrimary)),
              content: Text('${t.description} — ${fmt.format(t.amount)}', style: const TextStyle(color: AppColors.textSecondary)),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
                TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Apagar', style: TextStyle(color: AppColors.danger))),
              ],
            ),
          ),
          onDismissed: (_) => ref.read(financeProvider.notifier).deleteTransaction(t.id),
          child: GestureDetector(
            onTap: () => _showEditSheet(context, ref, t),
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.surfaceBorder, width: 0.5),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38, height: 38,
                    decoration: BoxDecoration(
                      color: (isIncome ? AppColors.success : AppColors.danger).withOpacity(0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      isIncome ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                      color: isIncome ? AppColors.success : AppColors.danger,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.description, style: const TextStyle(color: AppColors.textPrimary, fontSize: 14, fontWeight: FontWeight.w500)),
                        Row(
                          children: [
                            Text(DateFormat('dd/MM/yyyy').format(t.date), style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                            if (t.paymentMethod == PaymentMethod.credit) ...[
                              const SizedBox(width: 6),
                              Icon(Icons.credit_card, color: AppColors.textMuted.withOpacity(0.6), size: 12),
                              if (t.installments > 1) Text(' ${t.installmentNumber}/${t.installments}', style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${isIncome ? '+' : '-'} ${fmt.format(t.amount)}',
                    style: TextStyle(color: isIncome ? AppColors.success : AppColors.danger, fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
        );
      },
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
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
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
                  const Text('Editar lançamento', style: TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w600)),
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

    final personal = state.expenses.where((e) => e.scope == 'personal').toList();
    final studio   = state.expenses.where((e) => e.scope == 'studio').toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: GestureDetector(
            onTap: () => _showAddSheet(context, ref),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.primary.withOpacity(0.3), width: 0.5),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_rounded, color: AppColors.primary, size: 18),
                  SizedBox(width: 8),
                  Text('Nova despesa fixa', style: TextStyle(color: AppColors.primary, fontSize: 14, fontWeight: FontWeight.w500)),
                ],
              ),
            ),
          ),
        ),
        if (state.expenses.isEmpty)
          const Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.repeat_rounded, color: AppColors.textMuted, size: 48),
                  SizedBox(height: 12),
                  Text('Nenhuma despesa fixa ainda', style: TextStyle(color: AppColors.textSecondary, fontSize: 14)),
                  SizedBox(height: 4),
                  Text('Aluguel, internet, contas mensais...', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                ],
              ),
            ),
          )
        else
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                if (personal.isNotEmpty) ...[
                  _SectionLabel(label: 'Casa / Pessoal', total: personal.where((e) => e.isActive).fold(0.0, (s, e) => s + e.amount), fmt: fmt),
                  ...personal.map((e) => _FixedTile(expense: e, fmt: fmt, ref: ref, isPaidThisMonth: state.isPaid(e.id, now.year, now.month))),
                  const SizedBox(height: 16),
                ],
                if (studio.isNotEmpty) ...[
                  _SectionLabel(label: 'Studio', total: studio.where((e) => e.isActive).fold(0.0, (s, e) => s + e.amount), fmt: fmt),
                  ...studio.map((e) => _FixedTile(expense: e, fmt: fmt, ref: ref, isPaidThisMonth: state.isPaid(e.id, now.year, now.month))),
                ],
                const SizedBox(height: 24),
              ],
            ),
          ),
      ],
    );
  }

  void _showAddSheet(BuildContext context, WidgetRef ref) => showFixedExpenseSheet(context, ref);
}

/// Add (existing == null) or edit a fixed expense.
void showFixedExpenseSheet(BuildContext context, WidgetRef ref, {FixedExpense? existing}) {
  final descCtrl = TextEditingController(text: existing?.description ?? '');
  final amountCtrl = TextEditingController(
      text: existing == null ? '' : existing.amount.toStringAsFixed(2).replaceAll('.', ','));
  final dueCtrl = TextEditingController(text: existing == null ? '' : '${existing.dueDay}');
  final cards = ref.read(paymentCardProvider).cards;
  String scope = existing?.scope ?? 'personal';
  PaymentMethod? paymentMethod = existing?.paymentMethod;
  PaymentCard? selectedCard;
  for (final c in cards) {
    if (c.id == existing?.cardId) selectedCard = c;
  }

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(existing == null ? 'Nova despesa fixa' : 'Editar despesa fixa',
                style: const TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w600)),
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
                for (final option in const [('personal', 'Casa / Pessoal'), ('studio', 'Studio')]) ...[
                  if (option.$1 == 'studio') const SizedBox(width: 10),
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
          border: Border.all(color: AppColors.surfaceBorder, width: 0.5),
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

class _SectionLabel extends StatelessWidget {
  final String label;
  final double total;
  final NumberFormat fmt;
  const _SectionLabel({required this.label, required this.total, required this.fmt});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.5)),
          Text(fmt.format(total), style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
        ],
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
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.surfaceBorder, width: 0.5),
      ),
      child: Row(
        children: [
          // "Pago este mês" toggle
          GestureDetector(
            onTap: () {
              if (isPaidThisMonth) {
                ref.read(fixedExpenseProvider.notifier).unmarkPaid(expense.id, now.year, now.month);
              } else {
                ref.read(fixedExpenseProvider.notifier).markPaid(expense.id, now.year, now.month);
              }
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 26, height: 26,
              decoration: BoxDecoration(
                color: isPaidThisMonth ? AppColors.success.withOpacity(0.15) : AppColors.surfaceLight,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: isPaidThisMonth ? AppColors.success : AppColors.surfaceBorder),
              ),
              child: isPaidThisMonth
                  ? const Icon(Icons.check_rounded, size: 14, color: AppColors.success)
                  : null,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => showFixedExpenseSheet(context, ref, existing: expense),
              child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(expense.description,
                    style: TextStyle(
                        color: expense.isActive ? (isPaidThisMonth ? AppColors.textMuted : AppColors.textPrimary) : AppColors.textMuted,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        decoration: (isPaidThisMonth || !expense.isActive) ? TextDecoration.lineThrough : null)),
                Row(
                  children: [
                    if (expense.dueDay > 0)
                      Text('Vence dia ${expense.dueDay}', style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
                    if (!expense.isActive) ...[
                      if (expense.dueDay > 0) const Text(' · ', style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
                      const Text('Inativa', style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
                    ],
                    if (isPaidThisMonth) ...[
                      if (expense.dueDay > 0) const Text(' · ', style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
                      const Text('Pago', style: TextStyle(color: AppColors.success, fontSize: 11)),
                    ],
                    if (expense.isOnCard) const Text(' · no cartão', style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
                  ],
                ),
              ],
            ),
            ),
          ),
          Text(fmt.format(expense.amount),
              style: TextStyle(
                  color: isPaidThisMonth ? AppColors.textMuted : (expense.isActive ? AppColors.danger : AppColors.textMuted),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  decoration: isPaidThisMonth ? TextDecoration.lineThrough : null)),
          const SizedBox(width: 8),
          // Active/inactive toggle
          GestureDetector(
            onTap: () => ref.read(fixedExpenseProvider.notifier).toggle(expense.id),
            child: Icon(
              expense.isActive ? Icons.visibility_rounded : Icons.visibility_off_rounded,
              color: expense.isActive ? AppColors.textMuted : AppColors.surfaceBorder,
              size: 18,
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: () => showDialog(
              context: context,
              builder: (dlg) => AlertDialog(
                backgroundColor: AppColors.surface,
                title: const Text('Apagar despesa fixa?', style: TextStyle(color: AppColors.textPrimary)),
                content: Text('${expense.description} — ${fmt.format(expense.amount)}', style: const TextStyle(color: AppColors.textSecondary)),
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
            ),
            child: const Icon(Icons.delete_outline_rounded, color: AppColors.textMuted, size: 18),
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
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: GestureDetector(
            onTap: () => _showAddReceivable(context, ref),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.success.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.success.withOpacity(0.3), width: 0.5),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_rounded, color: AppColors.success, size: 18),
                  SizedBox(width: 8),
                  Text('Adicionar recebimento futuro', style: TextStyle(color: AppColors.success, fontSize: 14, fontWeight: FontWeight.w500)),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: finance.receivables.isEmpty
              ? const Center(
                  child: Text('Nenhum recebimento cadastrado', style: TextStyle(color: AppColors.textSecondary, fontSize: 14)),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: finance.receivables.length,
                  itemBuilder: (context, i) {
                    final r = finance.receivables[i];
                    final received = r.status == ReceivableStatus.received;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.surfaceBorder, width: 0.5),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 38, height: 38,
                            decoration: BoxDecoration(
                              color: (received ? AppColors.textMuted : AppColors.success).withOpacity(0.15),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              received ? Icons.check_rounded : Icons.schedule_rounded,
                              color: received ? AppColors.textMuted : AppColors.success,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(r.description,
                                    style: TextStyle(
                                        color: received ? AppColors.textMuted : AppColors.textPrimary,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w500,
                                        decoration: received ? TextDecoration.lineThrough : null)),
                                Text(DateFormat('dd/MM/yyyy').format(r.expectedDate), style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(fmt.format(r.amountToReceive),
                                  style: TextStyle(color: received ? AppColors.textMuted : AppColors.success, fontSize: 14, fontWeight: FontWeight.w600)),
                              if (received)
                                GestureDetector(
                                  onTap: () => _confirmUndo(context, ref, r),
                                  child: const Text('Desfazer', style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
                                )
                              else
                                GestureDetector(
                                  onTap: () => _confirmReceived(context, ref, r),
                                  child: const Text('Recebido', style: TextStyle(color: AppColors.success, fontSize: 11, fontWeight: FontWeight.w600)),
                                ),
                            ],
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () => _confirmDelete(context, ref, r),
                            child: const Icon(Icons.delete_outline_rounded, color: AppColors.textMuted, size: 18),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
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
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Recebimento futuro', style: TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w600)),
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
                    border: Border.all(color: AppColors.surfaceBorder, width: 0.5),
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
