import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'payment_card_provider.dart';
import 'package:uuid/uuid.dart';
import '../database/database_helper.dart';
import '../logic/budget.dart';
import '../models/week_item.dart';
import 'fiorino_provider.dart';
import 'finance_provider.dart';
import 'fixed_expense_provider.dart';
import 'settings_provider.dart';
import 'store_provider.dart';
import 'studio_provider.dart';

/// Transfers made to the savings box ("caixinha").
class SavingsNotifier extends StateNotifier<List<SavingsTransfer>> {
  SavingsNotifier() : super(const []) {
    load();
  }

  Future<void> load() async {
    final list = await DatabaseHelper.instance.getSavingsTransfers();
    if (mounted) state = list;
  }

  Future<void> add(double amount, {String? note}) async {
    if (amount <= 0) return;
    await DatabaseHelper.instance.saveSavingsTransfer(
      SavingsTransfer(id: const Uuid().v4(), date: DateTime.now(), amount: amount, note: note),
    );
    await load();
  }

  Future<void> delete(String id) async {
    await DatabaseHelper.instance.deleteSavingsTransfer(id);
    await load();
  }
}

final savingsProvider = StateNotifierProvider<SavingsNotifier, List<SavingsTransfer>>((ref) => SavingsNotifier());

double transferredIn(List<SavingsTransfer> list, DateTime month) =>
    list.where((t) => t.date.year == month.year && t.date.month == month.month).fold(0.0, (s, t) => s + t.amount);

/// This month's budget, same inputs as the home screen ("posso gastar").
final currentBudgetProvider = Provider<BudgetSnapshot>((ref) {
  final now = DateTime.now();
  final finance = ref.watch(financeProvider);
  final fixedState = ref.watch(fixedExpenseProvider);
  final fiorino = ref.watch(fiorinoProvider);
  final studio = ref.watch(studioProvider);
  final storeMonth = ref.watch(storeMonthProvider);
  return computeBudget(
    now: now,
    transactions: finance.transactions,
    receivables: finance.receivables,
    personalFixed: fixedState.personalExpenses,
    paidFixedExpenseIds: fixedState.paidIds(now.year, now.month),
    // Fixas da Fiorino saem do livre da Fiorino antes de virar renda da casa.
    fiorinoMonthAvailable: fiorino.monthAvailableReceived - fixedState.fiorinoTotal,
    // Studio = pró-labore dos atendimentos + retirada da Loja.
    studioMonthProlabore: studio.monthProlabore + storeMonth.withdrawal,
    reservePercent: ref.watch(reservePercentProvider),
    cards: ref.watch(paymentCardProvider).cards,
    billPayments: ref.watch(paymentCardProvider).billPayments,
  );
});

/// What still has to go to the savings box this month: the month's "guardar" minus what
/// was already transferred.
final savingsDueProvider = Provider<({double target, double transferred, double due})>((ref) {
  final target = ref.watch(currentBudgetProvider).reserve;
  final transferred = transferredIn(ref.watch(savingsProvider), DateTime.now());
  final due = target - transferred;
  return (target: target, transferred: transferred, due: due > 0.009 ? due : 0);
});
