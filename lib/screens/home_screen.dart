import 'dart:async';
import 'dart:math' as math;
import '../logic/outlook.dart';
import '../logic/ai_context.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_theme.dart';
import '../widgets/ui.dart';
import '../providers/finance_provider.dart';
import '../providers/task_provider.dart';
import '../providers/fiorino_provider.dart';
import '../providers/studio_provider.dart';
import '../providers/store_provider.dart';
import '../providers/fixed_expense_provider.dart';
import '../providers/payment_card_provider.dart';
import '../providers/settings_provider.dart';
import '../models/task.dart';
import '../models/receivable.dart';
import '../models/transaction.dart';
import '../services/ai_service.dart';
import '../services/supabase_service.dart';
import '../services/widget_service.dart';
import '../services/sync_service.dart';
import '../logic/budget.dart';
import '../logic/money.dart';
import '../logic/card_bills.dart';
import '../logic/upcoming.dart';
import '../logic/store_finance.dart';
import '../logic/launch_days.dart';
import '../models/week_item.dart' show dayOnly, weekStart;
import '../providers/savings_provider.dart';
import '../widgets/savings_nudge.dart';
import 'auth_screen.dart';
import 'household_screen.dart';
import 'login_screen.dart';
import 'fiorino_screen.dart';
import 'studio_screen.dart';
import 'cards_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkMonthChange());
  }

  Future<void> _handleCloudSync() async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => SupabaseService.isSignedIn ? const HouseholdScreen() : const AuthScreen(),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _checkMonthChange() async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final currentKey = '${now.year}-${now.month}';
    final lastKey = prefs.getString('last_opened_month') ?? '';

    if (lastKey.isNotEmpty && lastKey != currentKey && mounted) {
      final parts = lastKey.split('-');
      final lastMonth = DateTime(int.parse(parts[0]), int.parse(parts[1]));
      _showMonthChangeDialog(lastMonth);
    }
    await prefs.setString('last_opened_month', currentKey);
  }

  void _showMonthChangeDialog(DateTime lastMonth) {
    final fixedExpenses = ref.read(fixedExpenseProvider);
    final hasFixed = fixedExpenses.expenses.isNotEmpty;
    final monthName = DateFormat('MMMM', 'pt_BR').format(DateTime.now());

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Column(
          children: [
            Container(
              width: 52, height: 52,
              decoration: BoxDecoration(color: AppColors.primary.withOpacity(0.12), borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.calendar_month_rounded, color: AppColors.primary, size: 28),
            ),
            const SizedBox(height: 12),
            Text('Novo mês chegou!', style: AppText.title(size: 17)),
          ],
        ),
        content: Text(
          'Bem-vindo a $monthName! Hora de atualizar os lançamentos do mês.${hasFixed ? '\n\nVocê tem despesas fixas cadastradas. Deseja aplicá-las agora?' : ''}',
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 14, height: 1.5),
          textAlign: TextAlign.center,
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Lembrar depois', style: TextStyle(color: AppColors.textMuted)),
          ),
          if (hasFixed)
            ElevatedButton(
              onPressed: () {
                _applyFixedExpenses();
                Navigator.pop(ctx);
              },
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
              child: const Text('Aplicar despesas fixas'),
            )
          else
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
              child: const Text('Vamos lá!'),
            ),
        ],
      ),
    );
  }

  Future<void> _applyFixedExpenses() async {
    final fixedExpenses = ref.read(fixedExpenseProvider);
    final now = DateTime.now();
    DateTime dueIn(int day) => DateTime(now.year, now.month, day.clamp(1, daysInMonthOf(now)));

    // Deterministic ids: applying the same month on two devices must not duplicate expenses.
    // The date is the real due day, so expenses on a card land on the right bill.
    for (final fe in fixedExpenses.studioExpenses) {
      final entryId = fixedExpenseTransactionId(fe.id, now);
      await ref.read(studioProvider.notifier).addEntry(
        id: entryId,
        amount: fe.amount,
        type: 'expense',
        description: fe.description,
        category: fe.category.isEmpty ? null : fe.category,
        date: dueIn(fe.dueDay),
        notes: 'Despesa fixa aplicada automaticamente',
        paymentMethod: fe.paymentMethod,
        cardId: fe.isOnCard ? fe.cardId : null,
      );
      if (fe.isOnCard) {
        // Mirror in Finance so it shows on the card bill (not counted twice in the budget).
        await ref.read(financeProvider.notifier).addTransaction(Transaction(
          id: '$entryId-card',
          description: '[Studio] ${fe.description}',
          amount: fe.amount,
          type: TransactionType.expense,
          date: dueIn(fe.dueDay),
          paymentMethod: PaymentMethod.credit,
          cardId: fe.cardId,
          studioEntryId: entryId,
        ));
      }
    }

    for (final fe in fixedExpenses.personalExpenses) {
      await ref.read(financeProvider.notifier).addTransaction(Transaction(
        id: fixedExpenseTransactionId(fe.id, now),
        description: fe.description,
        amount: fe.amount,
        type: TransactionType.expense,
        category: fe.category.isEmpty ? null : fe.category,
        date: dueIn(fe.dueDay),
        paymentMethod: fe.paymentMethod,
        cardId: fe.isOnCard ? fe.cardId : null,
      ));
    }
  }

  static int daysInMonthOf(DateTime d) => DateTime(d.year, d.month + 1, 0).day;

  @override
  Widget build(BuildContext context) {
    final finance = ref.watch(financeProvider);
    final tasks = ref.watch(taskProvider);
    final fiorino = ref.watch(fiorinoProvider);
    final studio = ref.watch(studioProvider);
    final fixedState = ref.watch(fixedExpenseProvider);
    final cardState = ref.watch(paymentCardProvider);
    final reservePercent = ref.watch(reservePercentProvider);
    final fmt = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

    // Renda combinada: Finance (pessoal) + Fiorino disponível + pró-labore do Studio
    final now = DateTime.now();
    // Studio = pró-labore dos atendimentos + retirada da Loja.
    final studioIncome = studio.monthProlabore + ref.watch(storeMonthProvider).withdrawal;
    final budget = computeBudget(
      now: now,
      transactions: finance.transactions,
      receivables: finance.receivables,
      personalFixed: fixedState.personalExpenses,
      paidFixedExpenseIds: fixedState.paidIds(now.year, now.month),
      fiorinoMonthAvailable: fiorino.monthAvailableReceived - fixedState.fiorinoTotal,
      studioMonthProlabore: studioIncome,
      reservePercent: reservePercent,
      cards: cardState.cards,
      billPayments: cardState.billPayments,
    );
    // Progressão: o que sobrou nos meses fechados do ano + o que este mês guarda.
    final store = ref.watch(storeProvider);
    final closed = closedMonthSavings(
      now: now,
      transactions: finance.transactions,
      receivables: finance.receivables,
      personalFixed: fixedState.personalExpenses,
      paidFor: (m) => fixedState.paidIds(m.year, m.month),
      cards: cardState.cards,
      billPayments: cardState.billPayments,
      incomeFor: (m) => (
        fiorino.availableReceivedIn(m) - fixedState.fiorinoTotal,
        studio.prolaboreIn(m) +
            storeMonth(month: m, sales: store.sales, studioExpenses: studio.storeAndSharedExpenses, config: store.config).withdrawal,
      ),
    );
    final yearSaved = closed.fold(0.0, (s, m) => s + m.leftover) + budget.reserve;
    final dailyMin = ref.watch(dailyMinProvider);
    final cashOnHand = budget.monthIncome - budget.spentToDate - ref.watch(savingsDueProvider).transferred;
    // Fixas por bloco para a previsão. Casa: as que faltam pagar. Fiorino: já saem inteiras
    // da renda que vai para a casa (logo, do caixa). Studio e Loja: só contam no caixa quando
    // lançadas como gasto no Studio; as que ainda não foram lançadas entram aqui.
    final studioEntryIds = {for (final e in [...studio.entries, ...studio.storeExpenses]) e.id};
    final studioFixedOpen = fixedState.studioExpenses
        .where((fe) => !studioEntryIds.contains(fixedExpenseTransactionId(fe.id, now)))
        .fold(0.0, (s, fe) => s + fe.amount);
    final paidNow = fixedState.paidIds(now.year, now.month);
    final fiorinoFixedOpen = fixedState.fiorinoExpenses.where((fe) => !paidNow.contains(fe.id)).fold(0.0, (s, fe) => s + fe.amount);
    // Cofrinhos ligados: só a parte livre do mínimo chega à casa. Pesa Fiorino e Studio pelo
    // que cada um faturou no mês (meio a meio enquanto não há lançamentos).
    final fioGross = fiorino.monthEarned, studioGross = studio.monthRevenue;
    final fioWeight = fioGross + studioGross > 0 ? fioGross / (fioGross + studioGross) : 0.5;
    final netShare = fioWeight * fiorino.config.availablePercent + (1 - fioWeight) * studio.config.availablePercent;
    final outlook = monthOutlook(
      netShare: netShare,
      now: now,
      dailyMin: dailyMin,
      cashOnHand: cashOnHand,
      pendingFixed: budget.pendingFixed + budget.pendingCards + studioFixedOpen,
      weeklyBudget: budget.weeklyBudget,
      launchedToday: fiorino.todayEntry != null || studio.hasTodayRevenue,
    );
    // Média por dia de trabalho do que já ficou para a casa (sugestão para o mínimo).
    final dailyAverage = (fiorino.monthAvailableReceived + studioIncome) / workdaysSoFar(now);
    final combinedMonthExpenses = budget.monthExpenses;
    final pendingFixed = budget.pendingBills;
    final combinedWeeklyBudget = budget.weeklyBudget;

    final currentMonthReceivables = budget.receivablesDue;

    final upcoming = upcomingPayments(
      now: now,
      fixedExpenses: fixedState.expenses,
      fixedPayments: fixedState.payments,
      cards: cardState.cards,
      transactions: finance.transactions,
      billPayments: cardState.billPayments,
    );
    // What is still owed on cards: unpaid closed bills + what the open bills already have.
    final cardTotal = cardState.cards.fold(0.0, (s, c) {
      final bills = cardBillsAt(c, finance.transactions, cardState.billPayments, now);
      final toPay = bills.toPay != null && !bills.toPay!.isPaid ? bills.toPay!.total : 0.0;
      return s + toPay + (bills.open.isPaid ? 0 : bills.open.total);
    });
    // Faturas que vencem nos próximos meses (compras de agora): só para acompanhar.
    final cardsLater = cardState.cards.fold(0.0, (s, c) {
      final open = cardBillsAt(c, finance.transactions, cardState.billPayments, now).open;
      final later = open.dueDate.year * 12 + open.dueDate.month > now.year * 12 + now.month;
      return s + (later && !open.isPaid && open.total > 0 ? open.total : 0);
    });

    if (!finance.isLoading && !fiorino.isLoading && !cardState.isLoading && !fixedState.isLoading) {
      final topTasks = tasks.pendingTasks.take(3).map((t) => t.title).toList();
      WidgetsBinding.instance.addPostFrameCallback((_) => WidgetService.update(
            weeklyBudget: combinedWeeklyBudget,
            receivables: currentMonthReceivables,
            monthExpenses: combinedMonthExpenses,
            pendingFixed: pendingFixed,
            available: budget.spendable,
            reserve: budget.reserve,
            cashOnHand: budget.monthIncome - budget.spentToDate - ref.read(savingsDueProvider).transferred,
            // Meter positions in % of the month's income (-1 hides the bar when there is no income).
            meterUsed: budget.monthIncome > 0
                ? (((budget.monthExpenses + budget.pendingBills) / budget.monthIncome) * 100).round().clamp(0, 100)
                : -1,
            meterReserveEnd: budget.monthIncome > 0
                ? (((budget.monthExpenses + budget.pendingBills + budget.reserve) / budget.monthIncome) * 100).round().clamp(0, 100)
                : -1,
            weekUntil: 'até ${DateFormat("EEE dd/MM", 'pt_BR').format(_weekEnd(now)).replaceAll('.', '')}',
            fiorinoToday: fiorino.todayEntry?.amount,
            topTasks: topTasks,
            // The widget lists everything for the next ~2 months so no date is forgotten.
            payments: upcomingPayments(
              now: now,
              fixedExpenses: fixedState.expenses,
              fixedPayments: fixedState.payments,
              cards: cardState.cards,
              transactions: finance.transactions,
              billPayments: cardState.billPayments,
              horizonDays: 62,
            ),
          ));
    }

    final dateLabel = DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(now);
    final topPending = tasks.pendingTasks.take(3).toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            // ── Header: greeting + date, then the three actions ──────────────────
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.xl, AppSpace.gutter, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_greeting(), style: AppText.title(size: 22)),
                          const SizedBox(height: 2),
                          Text(
                            dateLabel[0].toUpperCase() + dateLabel.substring(1),
                            style: AppText.body(size: 13, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    HeaderIconButton(
                      icon: Icons.auto_awesome_rounded,
                      color: AppColors.primaryLight,
                      tooltip: 'Análise da IA',
                      onTap: () => _showAiAnalysis(
                        context,
                        buildAiContext(
                          now: now,
                          finance: finance,
                          fiorino: fiorino,
                          studio: studio,
                          store: store,
                          storeNow: ref.read(storeMonthProvider),
                          fixed: fixedState,
                          budget: budget,
                          cardTotal: cardTotal,
                          cashOnHand: cashOnHand,
                          transferredToSavings: ref.read(savingsDueProvider).transferred,
                          reservePercent: reservePercent,
                          yearSaved: yearSaved,
                          dailyMin: dailyMin,
                          outlook: outlook,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    // Red cloud = something did not reach the cloud (tap for details).
                    ValueListenableBuilder<SyncState>(
                      valueListenable: SyncService.state,
                      builder: (_, sync, __) => HeaderIconButton(
                        tooltip: 'Sincronização',
                        onTap: _handleCloudSync,
                        icon: !SupabaseService.isSignedIn
                            ? Icons.cloud_off_outlined
                            : sync == SyncState.error
                                ? Icons.cloud_sync_outlined
                                : sync == SyncState.syncing
                                    ? Icons.cloud_upload_outlined
                                    : Icons.cloud_done_outlined,
                        color: !SupabaseService.isSignedIn
                            ? AppColors.textMuted
                            : sync == SyncState.error
                                ? AppColors.danger
                                : AppColors.primaryLight,
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    HeaderIconButton(
                      icon: Icons.logout_rounded,
                      tooltip: 'Sair',
                      onTap: () => LoginScreen.logout(context),
                    ),
                  ],
                ),
              ),
            ),

            // ── Lançamentos da semana (estilo check-in) + caixinha ──
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.lg, AppSpace.gutter, 0),
                child: _LaunchWeek(
                  days: launchDays(
                    transactions: finance.transactions,
                    fiorino: fiorino.entries,
                    studio: [...studio.entries, ...studio.storeExpenses],
                    sales: store.sales,
                  ),
                  now: now,
                  fmt: fmt,
                  onCaixinha: () => showSavingsNudge(context, ref, afterLaunch: false),
                ),
              ),
            ),

            // ── Hero: what can be spent this week, and where the month's money goes ──
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.xl, AppSpace.gutter, 0),
                child: _SpendHero(
                  budget: budget,
                  reservePercent: reservePercent,
                  cardTotal: cardsLater,
                  now: now,
                  fmt: fmt,
                  yearSaved: yearSaved,
                  // Em caixa: o que entrou − o que já saiu até hoje − o que foi para a caixinha.
                  cashOnHand: cashOnHand,
                  dailyMin: dailyMin,
                  onChangeReserve: () => _showReserveDialog(reservePercent, budget, closed, yearSaved),
                ),
              ),
            ),

            // ── Análise do mês: o que ainda vai entrar no ritmo do casal ──
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.md, AppSpace.gutter, 0),
                child: _MonthOutlookCard(
                  outlook: outlook,
                  dailyMin: dailyMin,
                  casaFixed: budget.pendingFixed,
                  cardsDue: budget.pendingCards,
                  cardsLater: cardsLater,
                  studioFixed: studioFixedOpen,
                  fiorinoFixed: fiorinoFixedOpen,
                  cashOnHand: cashOnHand,
                  yearSaved: yearSaved,
                  now: now,
                  fmt: fmt,
                  onEditDailyMin: () => _showDailyMinDialog(dailyMin, dailyAverage),
                ),
              ),
            ),

            // ── Próximos pagamentos (fixas + faturas) com datas exatas ─────────────
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.md, AppSpace.gutter, 0),
                child: _UpcomingPaymentsCard(items: upcoming, fmt: fmt),
              ),
            ),

            // ── Hoje: entradas do dia (Fiorino e Studio) ─────────────────────────────
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.md, AppSpace.gutter, 0),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _TodayTile(
                          icon: fiorino.todayEntry != null ? Icons.check_circle_rounded : Icons.local_shipping_rounded,
                          title: 'Fiorino',
                          value: fiorino.todayEntry != null ? fmt.format(fiorino.todayEntry!.amount) : 'Lançar hoje',
                          caption: fiorino.todayEntry != null
                              ? 'Entrada registrada'
                              : 'Mês: ${fmt.format(fiorino.monthAvailableReceived)} livre',
                          done: fiorino.todayEntry != null,
                          color: AppColors.accent,
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FiorinoScreen())),
                        ),
                      ),
                      const SizedBox(width: AppSpace.md),
                      Expanded(
                        child: _TodayTile(
                          icon: Icons.spa_rounded,
                          title: 'Studio',
                          value: studio.monthRevenue > 0 ? fmt.format(studio.monthProlabore) : 'Lançar',
                          caption: studio.monthRevenue > 0
                              ? 'Pró-labore · fat. ${fmt.format(studio.monthRevenue)}'
                              : 'Faturamento ou gastos',
                          done: studio.hasTodayRevenue,
                          color: const Color(0xFFE38BB0),
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StudioScreen())),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // ── Prioridades ──────────────────────────────────────────────────────────
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.md, AppSpace.gutter, 0),
                child: Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PanelHeader(
                        icon: Icons.flag_rounded,
                        iconColor: AppColors.primaryLight,
                        title: 'Prioridades de hoje',
                        subtitle: topPending.isEmpty ? 'Nada pendente' : '${tasks.pendingTasks.length} pendente${tasks.pendingTasks.length > 1 ? 's' : ''}',
                        trailing: tasks.isAnalyzing
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : null,
                      ),
                      if (topPending.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: AppSpace.md),
                          child: Row(
                            children: [
                              const Icon(Icons.check_circle_outline_rounded, color: AppColors.success, size: 18),
                              const SizedBox(width: AppSpace.sm),
                              Text('Nenhuma tarefa pendente', style: AppText.body()),
                            ],
                          ),
                        )
                      else
                        for (final task in topPending) _TaskPreviewTile(task: task),
                    ],
                  ),
                ),
              ),
            ),

            // ── A receber ────────────────────────────────────────────────────────────
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.md, AppSpace.gutter, 0),
                child: _BillsCountdown(receivables: finance.receivables, fmt: fmt),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      ),
    );
  }

  void _showReserveDialog(double current, BudgetSnapshot budget, List<MonthSaving> closed, double yearSaved) {
    final fmt = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Consumer(builder: (ctx, ref, _) {
        final pct = ref.watch(reservePercentProvider);
        final leftover = budget.leftoverAfterBills;
        final save = roundCents(leftover * pct);
        final free = leftover - save;
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SheetTitle('Guardar para progredir', subtitle: 'Vale para os dois celulares'),
                Text(
                  'Do que sobra depois das contas fixas, quanto guardar todo mês. '
                  'O resto é dividido pelas semanas que faltam; gastar não diminui o guardado.',
                  style: AppText.body(size: 13, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final p in ReservePercentNotifier.options)
                      ChoiceChip(
                        label: Text('${(p * 100).round()}%'),
                        selected: (p - pct).abs() < 0.001,
                        onSelected: (_) => ref.read(reservePercentProvider.notifier).set(p),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: AppColors.surfaceLight, borderRadius: BorderRadius.circular(AppRadius.control)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('ESTE MÊS', style: AppText.label()),
                      const SizedBox(height: 6),
                      _ReserveLine('Renda que já entrou', fmt.format(budget.monthIncome)),
                      _ReserveLine('Contas fixas do mês', '− ${fmt.format(budget.fixedTotal)}'),
                      _ReserveLine('Sobra', fmt.format(leftover), bold: true),
                      _ReserveLine('Guardar ${(pct * 100).round()}%', fmt.format(save), color: AppColors.success, bold: true),
                      _ReserveLine('Para gastar no mês (${(100 - pct * 100).round()}%)', fmt.format(free), color: AppColors.primaryLight),
                      _ReserveLine('Já na caixinha', fmt.format(ref.watch(savingsDueProvider).transferred)),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text('PROGRESSÃO ${DateTime.now().year}', style: AppText.label()),
                const SizedBox(height: 6),
                for (final m in closed)
                  _ReserveLine(toBeginningOfSentenceCase(DateFormat('MMMM', 'pt_BR').format(m.month)) ?? '',
                      'sobrou ${fmt.format(m.leftover)}'),
                _ReserveLine('Este mês (guardando)', fmt.format(save)),
                const Divider(height: 16),
                _ReserveLine('Guardado no ano', fmt.format(yearSaved - budget.reserve + save), bold: true, color: AppColors.success),
                const SizedBox(height: 4),
                Text('Meses fechados contam o que realmente sobrou (renda − gastos − contas).',
                    style: AppText.body(size: 11, color: AppColors.textMuted)),
              ],
            ),
          ),
        );
      }),
    );
  }

  /// Last day counted in "esta semana": Sunday, or the month's last day if that comes first.
  static DateTime _weekEnd(DateTime now) {
    final sunday = DateTime(now.year, now.month, now.day).add(Duration(days: 7 - now.weekday));
    final monthEnd = DateTime(now.year, now.month + 1, 0);
    return sunday.isAfter(monthEnd) ? monthEnd : sunday;
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Bom dia';
    if (h < 18) return 'Boa tarde';
    return 'Boa noite';
  }

  void _showAiAnalysis(BuildContext context, String contextText) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AiAnalysisSheet(contextText: contextText),
    );
  }

  void _showDailyMinDialog(double current, double average) {
    final fmt = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
    final ctrl = TextEditingController(text: current > 0 ? current.toStringAsFixed(0) : '');
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SheetTitle('Mínimo do casal por dia', subtitle: 'Segunda a sábado · vale para os dois celulares'),
            Text(
              'O mínimo que vocês dois fazem juntos num dia de trabalho. A análise usa esse valor '
              'para mostrar o que ainda vai entrar até o fim do mês.',
              style: AppText.body(size: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Valor por dia', prefixText: 'R\$ '),
            ),
            if (average > 0) ...[
              const SizedBox(height: 8),
              Text('Pelo que já entrou este mês, a média é ${fmt.format(average)} por dia de trabalho.',
                  style: AppText.body(size: 12, color: AppColors.textMuted)),
            ],
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                final v = double.tryParse(ctrl.text.replaceAll('.', '').replaceAll(',', '.').trim()) ?? 0;
                ref.read(dailyMinProvider.notifier).set(v < 0 ? 0 : v);
                Navigator.pop(ctx);
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AiAnalysisSheet extends StatefulWidget {
  /// The month's numbers by block (Casa, Fiorino, Studio, Loja), from [buildAiContext].
  final String contextText;
  const _AiAnalysisSheet({required this.contextText});

  @override
  State<_AiAnalysisSheet> createState() => _AiAnalysisSheetState();
}

class _AiAnalysisSheetState extends State<_AiAnalysisSheet> {
  /// The conversation: the analysis first, then questions and answers.
  final List<({bool fromUser, String text})> _turns = [];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  late final String _context;
  bool _loading = true;

  /// Index of the reply being "typed" on screen (only the newest one animates).
  int _typingIndex = -1;

  static const _suggestions = [
    'Se eu gastar R\$ 100 hoje, como fica a semana?',
    'Dá para pagar todas as fixas este mês?',
    'Quanto dá para guardar até o fim do mês?',
    'O que posso cortar esta semana?',
  ];

  @override
  void initState() {
    super.initState();
    _context = widget.contextText;
    _ask();
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Sends [question] (or, with none, asks for the opening analysis).
  Future<void> _ask([String? question]) async {
    final q = question?.trim();
    if (q != null && q.isEmpty) return;
    setState(() {
      if (q == null) _turns.clear();
      if (q != null) _turns.add((fromUser: true, text: q));
      _loading = true;
    });
    _input.clear();
    _toBottom();
    final reply = await AiService.financialChat(_context, List.of(_turns));
    if (!mounted) return;
    setState(() {
      _turns.add((fromUser: false, text: reply.trim()));
      _typingIndex = _turns.length - 1;
      _loading = false;
    });
    _toBottom();
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final asked = _turns.any((t) => t.fromUser);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        margin: const EdgeInsets.only(top: 60),
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              width: 36, height: 4,
              decoration: BoxDecoration(color: Colors.white.withOpacity(0.15), borderRadius: BorderRadius.circular(4)),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Container(
                    width: 36, height: 36,
                    decoration: BoxDecoration(color: AppColors.primary.withOpacity(0.15), borderRadius: BorderRadius.circular(10)),
                    child: const Icon(Icons.auto_awesome_rounded, color: AppColors.primary, size: 18),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Synk · IA do casal', style: AppText.title(size: 17)),
                        const Text('Pergunte sobre o mês, no ritmo de vocês', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                      ],
                    ),
                  ),
                  if (!_loading)
                    TextButton.icon(
                      onPressed: () => _ask(),
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('Recomeçar'),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(height: 0.5, color: Colors.white.withOpacity(0.08)),
            Flexible(
              child: ListView(
                controller: _scroll,
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                children: [
                  for (var i = 0; i < _turns.length; i++)
                    _ChatBubble(
                      key: ValueKey('turn-$i-${_turns[i].text.hashCode}'),
                      text: _turns[i].text,
                      fromUser: _turns[i].fromUser,
                      typing: i == _typingIndex,
                      onGrow: _toBottom,
                    ),
                  if (_loading) _TypingDots(label: _turns.isEmpty ? 'Synk está lendo o mês de vocês' : 'Synk está pensando'),
                  if (!_loading && !asked && _turns.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text('Pergunte algo, por exemplo:', style: AppText.body(size: 12, color: AppColors.textMuted)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final q in _suggestions)
                          ActionChip(
                            label: Text(q, style: const TextStyle(fontSize: 12)),
                            onPressed: () => _ask(q),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            Container(height: 0.5, color: Colors.white.withOpacity(0.08)),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        enabled: !_loading,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        onSubmitted: _ask,
                        decoration: const InputDecoration(hintText: 'Tire uma dúvida sobre o mês...', isDense: true),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton.filled(
                      onPressed: _loading ? null : () => _ask(_input.text),
                      icon: const Icon(Icons.send_rounded, size: 18),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One message. The newest reply is revealed a few words at a time, like it is being typed.
class _ChatBubble extends StatefulWidget {
  final String text;
  final bool fromUser;
  final bool typing;
  final VoidCallback? onGrow;
  const _ChatBubble({super.key, required this.text, required this.fromUser, this.typing = false, this.onGrow});

  @override
  State<_ChatBubble> createState() => _ChatBubbleState();
}

class _ChatBubbleState extends State<_ChatBubble> {
  Timer? _timer;
  late int _shown;

  @override
  void initState() {
    super.initState();
    _shown = widget.typing ? 0 : widget.text.length;
    if (widget.typing) {
      // ~2.5 s for a long answer, faster for short ones.
      final step = (widget.text.length / 120).ceil().clamp(2, 12);
      _timer = Timer.periodic(const Duration(milliseconds: 20), (t) {
        if (!mounted) return t.cancel();
        setState(() => _shown = (_shown + step).clamp(0, widget.text.length));
        if (_shown % (step * 25) < step) widget.onGrow?.call();
        if (_shown >= widget.text.length) {
          t.cancel();
          widget.onGrow?.call();
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fromUser = widget.fromUser;
    final done = _shown >= widget.text.length;
    final style = TextStyle(color: AppColors.textPrimary, fontSize: fromUser ? 13.5 : 14, height: 1.55);
    return Align(
      alignment: fromUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * (fromUser ? 0.78 : 0.92)),
        decoration: BoxDecoration(
          color: fromUser ? AppColors.primary.withOpacity(0.18) : AppColors.surfaceLight,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(14),
            topRight: const Radius.circular(14),
            bottomLeft: Radius.circular(fromUser ? 14 : 4),
            bottomRight: Radius.circular(fromUser ? 4 : 14),
          ),
          border: fromUser ? null : Border.all(color: AppColors.primary.withOpacity(0.12)),
        ),
        child: done
            ? SelectableText(widget.text, style: style)
            : Text.rich(TextSpan(children: [
                TextSpan(text: widget.text.substring(0, _shown)),
                const TextSpan(text: ' ▍', style: TextStyle(color: AppColors.primaryLight)),
              ]), style: style),
      ),
    );
  }
}

/// "Synk está pensando" with three pulsing dots.
class _TypingDots extends StatefulWidget {
  final String label;
  const _TypingDots({required this.label});

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.surfaceLight,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.primary.withOpacity(0.12)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          AnimatedBuilder(
            animation: _c,
            builder: (_, __) => Row(children: [
              for (var i = 0; i < 3; i++)
                Container(
                  width: 7,
                  height: 7,
                  margin: const EdgeInsets.only(right: 4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.primaryLight.withOpacity(
                      0.3 + 0.7 * (0.5 + 0.5 * math.sin((_c.value * 2 * math.pi) - i * 0.9)).clamp(0.0, 1.0),
                    ),
                  ),
                ),
            ]),
          ),
          const SizedBox(width: 8),
          Text(widget.label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
        ]),
      ),
    );
  }
}

/// The hero: "posso gastar esta semana", the week strip, the month meter and one status line.
/// All numbers come from [BudgetSnapshot]; this widget only presents them.
class _SpendHero extends StatelessWidget {
  final BudgetSnapshot budget;
  final double reservePercent;
  final double cardTotal;
  final DateTime now;
  final NumberFormat fmt;
  final double yearSaved;
  final double cashOnHand;
  final double dailyMin;
  final VoidCallback onChangeReserve;

  const _SpendHero({
    this.dailyMin = 0,
    required this.budget,
    required this.reservePercent,
    required this.cardTotal,
    required this.now,
    required this.fmt,
    required this.yearSaved,
    required this.cashOnHand,
    required this.onChangeReserve,
  });

  @override
  Widget build(BuildContext context) {
    final weekly = budget.weeklyBudget;
    final over = weekly < 0;
    final sunday = DateTime(now.year, now.month, now.day).add(Duration(days: 7 - now.weekday));
    final monthEnd = DateTime(now.year, now.month + 1, 0);
    final until = sunday.isAfter(monthEnd) ? monthEnd : sunday;
    final income = budget.monthIncome;
    final committedShare = income > 0 ? (budget.monthExpenses + budget.pendingBills) / income : 0.0;

    // One status sentence, most urgent first.
    final Tone tone;
    final IconData icon;
    final String status;
    if (income <= 0) {
      tone = Tone.neutral;
      icon = Icons.info_outline_rounded;
      status = 'Lance as receitas do mês para o app calcular quanto dá para gastar.';
    } else if (over) {
      tone = Tone.warn;
      icon = Icons.wb_twilight_rounded;
      final days = dailyMin > 0 ? (weekly.abs() / dailyMin).ceil() : 0;
      status = days > 0
          ? 'Semana ${fmt.format(weekly.abs())} acima do planejado. No ritmo de vocês, '
              '$days dia${days > 1 ? 's' : ''} de trabalho cobre${days > 1 ? 'm' : ''} isso.'
          : 'Semana ${fmt.format(weekly.abs())} acima do planejado. Segure os extras até a próxima entrada.';
    } else if (committedShare > 0.8) {
      tone = Tone.info;
      icon = Icons.info_outline_rounded;
      status = '${(committedShare * 100).round()}% do que já entrou tem destino certo. Normal antes das próximas entradas.';
    } else if (budget.pendingBills > 0) {
      tone = Tone.info;
      icon = Icons.event_note_rounded;
      final parts = [
        if (budget.pendingFixed > 0) 'fixas ${fmt.format(budget.pendingFixed)}',
        if (budget.pendingCards > 0) 'faturas ${fmt.format(budget.pendingCards)}',
      ];
      status = 'Já reservado para pagar: ${parts.join(' · ')}.';
    } else {
      tone = Tone.good;
      icon = Icons.check_circle_outline_rounded;
      status = 'Tudo em dia. O guardado do mês está garantido.';
    }

    return Panel(
      padding: const EdgeInsets.all(AppSpace.xl),
      borderColor: over ? AppColors.warning.withOpacity(0.35) : AppColors.primary.withOpacity(0.28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('POSSO GASTAR ESTA SEMANA', style: AppText.label()),
                    const SizedBox(height: 2),
                    Text('até ${DateFormat("EEE dd/MM", 'pt_BR').format(until).replaceAll('.', '')}',
                        style: AppText.body(size: 12, color: AppColors.textMuted)),
                  ],
                ),
              ),
              WeekStrip(now: now),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              over ? '− ${fmt.format(weekly.abs())}' : fmt.format(weekly),
              style: AppText.money(40, color: over ? AppColors.warning : AppColors.textPrimary, weight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 2),
          Row(children: [
            Icon(Icons.account_balance_wallet_outlined, size: 14,
                color: cashOnHand < 0 ? AppColors.warning : AppColors.textSecondary),
            const SizedBox(width: 5),
            Text('Em caixa: ', style: AppText.body(size: 12.5, color: AppColors.textMuted)),
            Text(fmt.format(cashOnHand),
                style: AppText.figure(size: 13, color: cashOnHand < 0 ? AppColors.warning : AppColors.textPrimary)),
          ]),
          const SizedBox(height: AppSpace.xs),
          Text(
            budget.spendable > 0
                ? '${fmt.format(budget.spendable)} livres até o fim do mês, já sem o guardado, '
                    'divididos em ${budget.weeksLeft} semana${budget.weeksLeft > 1 ? 's' : ''}. Só conta dinheiro que já entrou.'
                : income <= 0
                    ? 'Cada dia de trabalho lançado aparece aqui.'
                    : 'O que já entrou está todo com destino (gastos, fixas e guardado). '
                        'Cada novo dia de trabalho libera espaço aqui.',
            style: AppText.body(size: 12, color: AppColors.textMuted),
          ),
          const SizedBox(height: AppSpace.lg),
          Text('RENDA DO MÊS  ${fmt.format(income)}', style: AppText.label(color: AppColors.textSecondary)),
          const SizedBox(height: AppSpace.sm),
          MonthMeter(
            fmt: fmt,
            segments: [
              MeterSegment('Gasto', budget.monthExpenses, AppColors.spent),
              MeterSegment('Fixas a pagar', budget.pendingFixed, AppColors.committed),
              MeterSegment('Faturas a pagar', budget.pendingCards, AppColors.accent),
              MeterSegment('Guardar', budget.reserve, AppColors.reserve),
              MeterSegment('Livre', budget.spendable > 0 ? budget.spendable : 0, AppColors.primary),
            ],
          ),
          const SizedBox(height: AppSpace.lg),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 16, color: toneColor(tone)),
              const SizedBox(width: AppSpace.sm),
              Expanded(child: Text(status, style: AppText.body(size: 12.5, color: toneColor(tone)))),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              StatusChip(
                icon: Icons.savings_outlined,
                tone: Tone.good,
                label: reservePercent > 0
                    ? 'Guardar ${(reservePercent * 100).round()}% da sobra · ${fmt.format(budget.reserve)}'
                    : 'Sem guardar · ajustar',
                onTap: onChangeReserve,
              ),
              if (yearSaved > 0)
                StatusChip(
                  icon: Icons.trending_up_rounded,
                  tone: Tone.good,
                  label: 'No ano: ${fmt.format(yearSaved)}',
                  onTap: onChangeReserve,
                ),
              if (budget.weeklyIfReceived > 0)
                StatusChip(
                  icon: Icons.schedule_rounded,
                  tone: Tone.info,
                  label: 'A receber: +${fmt.format(budget.weeklyIfReceived)}/semana',
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Compact daily-entry tile (Fiorino / Studio): state in words, value, tap to open.
class _TodayTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final String caption;
  final bool done;
  final Color color;
  final VoidCallback onTap;

  const _TodayTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.caption,
    required this.done,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Panel(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Expanded(child: Text(title.toUpperCase(), style: AppText.label(color: color))),
              Icon(Icons.chevron_right_rounded, size: 16, color: AppColors.textMuted),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: AppText.money(18, color: done ? AppColors.textPrimary : AppColors.textSecondary)),
          ),
          const SizedBox(height: 2),
          Text(caption, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.body(size: 11.5, color: AppColors.textMuted)),
        ],
      ),
    );
  }
}

/// "Próximos pagamentos": fixed expenses and card bills in due-date order, with a calendar
/// tile, a countdown and a one-tap "paid" check.
class _UpcomingPaymentsCard extends ConsumerWidget {
  final List<UpcomingPayment> items;
  final NumberFormat fmt;

  const _UpcomingPaymentsCard({required this.items, required this.fmt});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final weekTotal = items.where((p) => p.daysUntilAt(now) <= 7).fold(0.0, (s, p) => s + p.amount);
    final overdue = items.where((p) => p.isOverdueAt(now)).length;
    final shown = items.take(6).toList();

    return Panel(
      borderColor: overdue > 0 ? AppColors.danger.withOpacity(0.45) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PanelHeader(
            icon: Icons.event_note_rounded,
            iconColor: overdue > 0 ? AppColors.danger : AppColors.warning,
            title: 'Próximos pagamentos',
            subtitle: items.isEmpty
                ? 'Nada a pagar nos próximos dias'
                : overdue > 0
                    ? '$overdue atrasado${overdue > 1 ? 's' : ''} · 7 dias: ${fmt.format(weekTotal)}'
                    : 'Próximos 7 dias: ${fmt.format(weekTotal)}',
            subtitleColor: overdue > 0 ? AppColors.danger : null,
            trailing: IconButton(
              tooltip: 'Abrir cartões',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.credit_card_rounded, size: 20, color: AppColors.primaryLight),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CardsScreen())),
            ),
          ),
          if (items.isNotEmpty) const SizedBox(height: AppSpace.sm),
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            _UpcomingRow(payment: shown[i], now: now, fmt: fmt),
          ],
          if (items.length > shown.length)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.sm),
              child: Text('+ ${items.length - shown.length} depois — veja tudo em Planejar ou no widget',
                  style: AppText.body(size: 12, color: AppColors.textMuted)),
            ),
        ],
      ),
    );
  }
}

class _UpcomingRow extends ConsumerWidget {
  final UpcomingPayment payment;
  final DateTime now;
  final NumberFormat fmt;

  const _UpcomingRow({required this.payment, required this.now, required this.fmt});

  void _markPaid(BuildContext context, WidgetRef ref) {
    final isCard = payment.kind == UpcomingKind.cardBill;
    if (isCard) {
      ref.read(paymentCardProvider.notifier).markBillPaid(payment.refId, payment.year, payment.month, amount: payment.amount);
    } else {
      ref.read(fixedExpenseProvider.notifier).markPaid(payment.refId, payment.year, payment.month);
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('${payment.title} marcado como pago'),
      action: SnackBarAction(
        label: 'Desfazer',
        onPressed: () {
          if (isCard) {
            ref.read(paymentCardProvider.notifier).unmarkBillPaid(payment.refId, payment.year, payment.month);
          } else {
            ref.read(fixedExpenseProvider.notifier).unmarkPaid(payment.refId, payment.year, payment.month);
          }
        },
      ),
    ));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final days = payment.daysUntilAt(now);
    final tone = dueTone(days);
    final isCard = payment.kind == UpcomingKind.cardBill;
    final canMark = !(isCard && payment.isEstimate);
    final sub = [
      dueLabel(days),
      if (isCard && payment.isEstimate) 'fatura aberta, pode subir',
      if (isCard && !payment.isEstimate) 'fatura fechada',
      if (payment.isStudio) 'Studio',
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          DateTile(date: payment.dueDate, tone: tone),
          const SizedBox(width: AppSpace.md),
          // Name gets the full width; the amount sits with the countdown so narrow phones
          // never squeeze the name down to a few letters.
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(isCard ? Icons.credit_card_rounded : Icons.repeat_rounded, size: 13, color: AppColors.textMuted),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(payment.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.body(size: 13.5, color: AppColors.textPrimary, weight: FontWeight.w600)),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Expanded(
                      child: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: AppText.body(size: 11.5, color: tone == Tone.neutral ? AppColors.textMuted : toneColor(tone))),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Text(fmt.format(payment.amount), style: AppText.figure(size: 13.5)),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(
            width: 40,
            child: canMark
                ? IconButton(
                    tooltip: 'Marcar como pago',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.radio_button_unchecked_rounded, color: AppColors.textMuted, size: 22),
                    onPressed: () => _markPaid(context, ref),
                  )
                : null,
          ),
        ],
      ),
    );
  }
}

class _TaskPreviewTile extends StatelessWidget {
  final Task task;

  const _TaskPreviewTile({required this.task});

  @override
  Widget build(BuildContext context) {
    final (Tone tone, String? label) = switch (task.effectivePriority) {
      TaskPriority.urgent => (Tone.bad, 'Urgente'),
      TaskPriority.high => (Tone.warn, 'Alta'),
      TaskPriority.medium => (Tone.accent, null),
      _ => (Tone.neutral, null),
    };

    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: toneColor(tone), shape: BoxShape.circle),
            ),
          ),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(task.title, style: AppText.body(size: 14, color: AppColors.textPrimary, weight: FontWeight.w600)),
                if (task.aiReason != null)
                  Text(task.aiReason!, style: AppText.body(size: 12, color: AppColors.textMuted)),
              ],
            ),
          ),
          if (label != null) ...[
            const SizedBox(width: AppSpace.sm),
            StatusChip(label: label, tone: tone),
          ],
        ],
      ),
    );
  }
}

/// Pending receivables, by expected date.
class _BillsCountdown extends StatelessWidget {
  final List<Receivable> receivables;
  final NumberFormat fmt;

  const _BillsCountdown({required this.receivables, required this.fmt});

  @override
  Widget build(BuildContext context) {
    final pending = receivables.where((r) => r.status != ReceivableStatus.received).toList()
      ..sort((a, b) => a.expectedDate.compareTo(b.expectedDate));
    final total = pending.fold(0.0, (s, r) => s + r.amountToReceive);
    final today = DateTime.now();
    final day0 = DateTime(today.year, today.month, today.day);

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PanelHeader(
            icon: Icons.south_west_rounded,
            iconColor: AppColors.accent,
            title: 'A receber',
            subtitle: pending.isEmpty ? 'Nada pendente' : 'Total pendente: ${fmt.format(total)}',
          ),
          for (final r in pending.take(4)) ...[
            const SizedBox(height: AppSpace.sm),
            Builder(builder: (_) {
              final days = DateTime(r.expectedDate.year, r.expectedDate.month, r.expectedDate.day).difference(day0).inDays;
              final tone = days < 0 ? Tone.bad : days <= 3 ? Tone.warn : Tone.neutral;
              final label = days < 0
                  ? 'Atrasado ${-days} dia${days == -1 ? '' : 's'}'
                  : days == 0
                      ? 'Previsto para hoje'
                      : 'Em $days dia${days == 1 ? '' : 's'}';
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    DateTile(date: r.expectedDate, tone: tone),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.description,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.body(size: 13.5, color: AppColors.textPrimary, weight: FontWeight.w600)),
                          Text(label, style: AppText.body(size: 11.5, color: tone == Tone.neutral ? AppColors.textMuted : toneColor(tone))),
                        ],
                      ),
                    ),
                    Text(fmt.format(r.amountToReceive), style: AppText.figure(size: 13.5, color: AppColors.accent)),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}


class _ReserveLine extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  final Color? color;
  const _ReserveLine(this.label, this.value, {this.bold = false, this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Expanded(
          child: Text(label,
              style: AppText.body(size: 13, color: bold ? AppColors.textPrimary : AppColors.textSecondary, weight: bold ? FontWeight.w700 : FontWeight.w500)),
        ),
        Text(value, style: AppText.figure(size: bold ? 14.5 : 13.5, color: color ?? AppColors.textPrimary)),
      ]),
    );
  }
}


/// Week check-in, TotalPass style: which days had a launch, today's status and the
/// savings box ("caixinha") of the month.
class _LaunchWeek extends ConsumerWidget {
  final Set<DateTime> days;
  final DateTime now;
  final NumberFormat fmt;
  final VoidCallback onCaixinha;
  const _LaunchWeek({required this.days, required this.now, required this.fmt, required this.onCaixinha});

  static const _letters = ['S', 'T', 'Q', 'Q', 'S', 'S', 'D'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = dayOnly(now);
    final monday = weekStart(now);
    final doneToday = days.contains(today);
    final weekCount = [for (var i = 0; i < 7; i++) monday.add(Duration(days: i))].where(days.contains).length;
    final streak = launchStreak(days, now);
    final s = ref.watch(savingsDueProvider);

    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      borderColor: doneToday ? null : AppColors.warning.withOpacity(0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: Text('LANÇAMENTOS DA SEMANA', style: AppText.label())),
            if (streak >= 2) ...[
              const Icon(Icons.local_fire_department_rounded, size: 15, color: AppColors.warning),
              const SizedBox(width: 3),
              Text('$streak dias seguidos', style: AppText.body(size: 11.5, color: AppColors.warning, weight: FontWeight.w700)),
            ] else
              Text('$weekCount de 7', style: AppText.body(size: 11.5, color: AppColors.textMuted)),
          ]),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < 7; i++)
                Builder(builder: (_) {
                  final d = monday.add(Duration(days: i));
                  final hit = days.contains(d);
                  final isToday = d == today;
                  final future = d.isAfter(today);
                  final color = hit ? AppColors.success : (isToday ? AppColors.warning : AppColors.textMuted);
                  return Column(children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: hit ? AppColors.success.withOpacity(0.18) : Colors.transparent,
                        border: Border.all(
                          color: future ? AppColors.surfaceBorder : color.withOpacity(hit ? 0.9 : 0.6),
                          width: isToday ? 2 : 1.2,
                        ),
                      ),
                      child: hit
                          ? const Icon(Icons.check_rounded, size: 18, color: AppColors.success)
                          : Center(child: Text('${d.day}', style: AppText.body(size: 12, color: future ? AppColors.textMuted : color))),
                    ),
                    const SizedBox(height: 4),
                    Text(_letters[i], style: AppText.body(size: 10.5, color: isToday ? AppColors.textPrimary : AppColors.textMuted, weight: FontWeight.w700)),
                  ]);
                }),
            ],
          ),
          const SizedBox(height: 10),
          Row(children: [
            Icon(doneToday ? Icons.check_circle_rounded : Icons.edit_note_rounded, size: 16,
                color: doneToday ? AppColors.success : AppColors.warning),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                doneToday ? 'Lançado hoje. Bom trabalho!' : 'Hoje ainda sem lançamento: anote o que entrou e saiu.',
                style: AppText.body(size: 12.5, color: doneToday ? AppColors.textSecondary : AppColors.warning),
              ),
            ),
          ]),
          if (s.target > 0) ...[
            const Divider(height: 18),
            InkWell(
              onTap: onCaixinha,
              borderRadius: BorderRadius.circular(AppRadius.control),
              child: Row(children: [
                const Icon(Icons.savings_rounded, size: 16, color: AppColors.success),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    s.due > 0
                        ? 'Caixinha: transfira ${fmt.format(s.due)} (${fmt.format(s.transferred)} de ${fmt.format(s.target)})'
                        : 'Caixinha em dia: ${fmt.format(s.transferred)} guardados no mês',
                    style: AppText.body(size: 12.5, color: s.due > 0 ? AppColors.textPrimary : AppColors.success),
                  ),
                ),
                if (s.due > 0) Text('Transferir', style: AppText.body(size: 12.5, color: AppColors.primaryLight, weight: FontWeight.w700)),
              ]),
            ),
          ],
        ],
      ),
    );
  }
}


/// "Análise do mês": reads the month with what the couple still makes per working day, so a
/// negative week shows next to how it gets covered. Calm wording on purpose.
class _MonthOutlookCard extends StatelessWidget {
  final MonthOutlook outlook;
  final double dailyMin;
  final double casaFixed; // a pagar, sai da previsão
  final double cardsDue; // faturas que vencem este mês (ou atrasadas), sai da previsão
  final double cardsLater; // faturas dos próximos meses, só informativo
  final double studioFixed; // do Studio e da Loja ainda não lançadas, sai da previsão
  final double fiorinoFixed; // a pagar, já descontadas do caixa
  final double cashOnHand;
  final double yearSaved;
  final DateTime now;
  final NumberFormat fmt;
  final VoidCallback onEditDailyMin;

  const _MonthOutlookCard({
    required this.outlook,
    required this.dailyMin,
    required this.casaFixed,
    this.cardsDue = 0,
    this.cardsLater = 0,
    required this.studioFixed,
    required this.fiorinoFixed,
    required this.cashOnHand,
    required this.yearSaved,
    required this.now,
    required this.fmt,
    required this.onEditDailyMin,
  });

  @override
  Widget build(BuildContext context) {
    final monthEnd = DateTime(now.year, now.month + 1, 0);
    if (dailyMin <= 0) {
      return Panel(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Row(children: [
          const IconTile(icon: Icons.auto_awesome_rounded, color: AppColors.primaryLight, size: 34),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ANÁLISE DO MÊS', style: AppText.label()),
              const SizedBox(height: 2),
              Text('Informe quanto vocês fazem no mínimo por dia (seg–sáb) para ver o mês com o que ainda vai entrar.',
                  style: AppText.body(size: 12, color: AppColors.textSecondary)),
            ]),
          ),
          TextButton(onPressed: onEditDailyMin, child: const Text('Informar')),
        ]),
      );
    }

    final (headline, color, icon) = switch (outlook.mood) {
      OutlookMood.calm => ('Mês tranquilo, seguindo o plano', AppColors.success, Icons.sentiment_satisfied_alt_rounded),
      OutlookMood.onTrack => ('Aperto de momento, mês no caminho', AppColors.primaryLight, Icons.trending_up_rounded),
      OutlookMood.tight => ('Mês justo, mas dá para ajustar', AppColors.warning, Icons.tune_rounded),
    };
    final short = outlook.projectedEnd < 0 ? -outlook.projectedEnd : 0.0;
    final extraDays = short > 0 ? (short / dailyMin).ceil() : 0;

    final notes = <String>[
      if (outlook.daysToCoverWeek > 0)
        'A semana no negativo se resolve com ${outlook.daysToCoverWeek} dia${outlook.daysToCoverWeek > 1 ? 's' : ''} de trabalho.',
      if (cashOnHand < 0 && outlook.expected > -cashOnHand)
        'O caixa fica positivo de novo nos próximos dias de entrada.',
      if (outlook.mood == OutlookMood.calm && outlook.projectedEnd > 0)
        'Se o ritmo seguir, sobram ${fmt.format(outlook.projectedEnd)} no fim do mês além do guardado.',
      if (extraDays > 0)
        'Faltam ${fmt.format(short)}: segurar extras ou $extraDays dia${extraDays > 1 ? 's' : ''} acima do mínimo resolve.',
      if (yearSaved > 0) 'Vocês já guardaram ${fmt.format(yearSaved)} no ano. Isso é progresso.',
    ];

    return Panel(
      padding: const EdgeInsets.all(AppSpace.lg),
      borderColor: color.withOpacity(0.3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            IconTile(icon: icon, color: color, size: 34),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('ANÁLISE DO MÊS', style: AppText.label()),
                Text(headline, style: AppText.body(size: 14, color: AppColors.textPrimary, weight: FontWeight.w600)),
              ]),
            ),
          ]),
          const SizedBox(height: 10),
          InkWell(
            onTap: onEditDailyMin,
            borderRadius: BorderRadius.circular(AppRadius.control),
            child: _OutlookLine('Mínimo do casal', '${fmt.format(dailyMin)}/dia', trailingIcon: Icons.edit_rounded),
          ),
          _OutlookLine(
            'Ainda vai entrar (${outlook.workdaysLeft} dia${outlook.workdaysLeft == 1 ? '' : 's'} até ${DateFormat('dd/MM').format(monthEnd)})',
            '+ ${fmt.format(outlook.expected)}',
            color: AppColors.success,
          ),
          if (outlook.netShare < 0.999 && outlook.grossExpected > 0)
            Text(
              '   ${fmt.format(outlook.grossExpected)} brutos − cofrinhos (${((1 - outlook.netShare) * 100).round()}%)',
              style: AppText.body(size: 11, color: AppColors.textMuted),
            ),
          _OutlookLine('Em caixa hoje', fmt.format(cashOnHand)),
          if (casaFixed > 0 || studioFixed > 0 || fiorinoFixed > 0 || cardsDue > 0) ...[
            const SizedBox(height: 4),
            Text('CONTAS QUE FALTAM', style: AppText.label()),
            if (casaFixed > 0) _OutlookLine('   Fixas da casa', '− ${fmt.format(casaFixed)}'),
            if (cardsDue > 0) _OutlookLine('   Faturas do cartão', '− ${fmt.format(cardsDue)}'),
            if (studioFixed > 0) _OutlookLine('   Studio e Loja', '− ${fmt.format(studioFixed)}'),
            if (fiorinoFixed > 0)
              _OutlookLine('   Fiorino (já saiu do caixa)', fmt.format(fiorinoFixed), color: AppColors.textMuted),
          ],
          if (cardsLater > 0)
            _OutlookLine('   Cartão no próximo mês (fatura aberta)', fmt.format(cardsLater), color: AppColors.textMuted),
          const Divider(height: 14),
          _OutlookLine('Fechamento previsto', fmt.format(outlook.projectedEnd),
              bold: true, color: outlook.projectedEnd >= 0 ? AppColors.success : AppColors.warning),
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final n in notes)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(Icons.check_rounded, size: 14, color: color),
                  ),
                  const SizedBox(width: 6),
                  Expanded(child: Text(n, style: AppText.body(size: 12, color: AppColors.textSecondary))),
                ]),
              ),
          ],
          const SizedBox(height: 6),
          Text('Estimativa com o mínimo por dia; o que entrar acima disso é folga.',
              style: AppText.body(size: 10.5, color: AppColors.textMuted)),
        ],
      ),
    );
  }
}

class _OutlookLine extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  final Color? color;
  final IconData? trailingIcon;
  const _OutlookLine(this.label, this.value, {this.bold = false, this.color, this.trailingIcon});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Expanded(child: Text(label, style: AppText.body(size: 12.5, color: AppColors.textSecondary))),
        Text(value,
            style: AppText.figure(size: bold ? 15 : 13, color: color ?? AppColors.textPrimary)
                .copyWith(fontWeight: bold ? FontWeight.w700 : null)),
        if (trailingIcon != null) ...[
          const SizedBox(width: 6),
          Icon(trailingIcon, size: 13, color: AppColors.textMuted),
        ],
      ]),
    );
  }
}
