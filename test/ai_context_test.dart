import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:multisynk/logic/ai_context.dart';
import 'package:multisynk/logic/budget.dart';
import 'package:multisynk/logic/outlook.dart';
import 'package:multisynk/logic/store_finance.dart';
import 'package:multisynk/models/fiorino_entry.dart';
import 'package:multisynk/models/fixed_expense.dart';
import 'package:multisynk/models/store.dart';
import 'package:multisynk/models/studio_entry.dart';
import 'package:multisynk/models/transaction.dart';
import 'package:multisynk/providers/finance_provider.dart';
import 'package:multisynk/providers/fiorino_provider.dart';
import 'package:multisynk/providers/fixed_expense_provider.dart';
import 'package:multisynk/providers/store_provider.dart';
import 'package:multisynk/providers/studio_provider.dart';

/// A month with movement in every block, as the AI would receive it.
String sampleContext() {
  final now = DateTime.now();
  DateTime d(int day) => DateTime(now.year, now.month, day.clamp(1, now.day));

  final finance = FinanceState(transactions: [
    Transaction(id: 't1', description: 'Mercado', amount: 320, type: TransactionType.expense, date: d(2), category: 'Mercado'),
    Transaction(id: 't2', description: 'Gasolina carro', amount: 150, type: TransactionType.expense, date: d(3), category: 'Transporte'),
    Transaction(id: 't3', description: 'Pix recebido', amount: 200, type: TransactionType.income, date: d(1)),
  ]);
  final fiorino = FiorinoState(entries: [
    FiorinoEntry(id: 'f1', amount: 380, date: d(1), safetyPercent: 0.10, maintenancePercent: 0.10, km: 140),
    FiorinoEntry(id: 'f2', amount: 500, date: d(2), safetyPercent: 0.10, maintenancePercent: 0.10, km: 190,
        pendingAmount: 270, pendingSource: 'Lalamove', availableOn: d(2).add(const Duration(days: 7))),
    FiorinoEntry(id: 'f3', amount: 290, date: d(3), safetyPercent: 0.10, maintenancePercent: 0.10, km: 110),
  ]);
  final studio = StudioState(entries: [
    StudioEntry(id: 's1', amount: 450, type: 'revenue', description: 'Atendimentos', date: d(2)),
    StudioEntry(id: 's2', amount: 600, type: 'revenue', description: 'Atendimentos', date: d(3)),
    StudioEntry(id: 's3', amount: 90, type: 'expense', description: 'Material', date: d(3)),
  ]);
  final store = StoreState(sales: [
    StoreSale(id: 'v1', groupId: 'g1', date: d(2), name: 'Vestido', unitPrice: 189.9, unitCost: 80, paidAt: d(2)),
    StoreSale(id: 'v2', groupId: 'g2', date: d(3), name: 'Brinco', unitPrice: 59.9, unitCost: 22, paidAt: d(3)),
    StoreSale(id: 'v3', groupId: 'g3', date: d(3), name: 'Blusa', unitPrice: 99.9, unitCost: 40, clientName: 'Cliente'),
  ]);
  final fixed = FixedExpenseState(expenses: const [
    FixedExpense(id: 'x1', description: 'Aluguel', amount: 1400, scope: 'personal', dueDay: 10),
    FixedExpense(id: 'x2', description: 'Internet', amount: 120, scope: 'personal', dueDay: 15),
    FixedExpense(id: 'x3', description: 'Seguro Fiorino', amount: 280, scope: 'fiorino', dueDay: 20),
    FixedExpense(id: 'x4', description: 'Aluguel da sala', amount: 600, scope: 'studio', dueDay: 5),
  ]);
  final storeNow = storeMonth(month: now, sales: store.sales, studioExpenses: const [], config: store.config);
  final budget = computeBudget(
    now: now,
    transactions: finance.transactions,
    receivables: const [],
    personalFixed: fixed.personalExpenses,
    fiorinoMonthAvailable: fiorino.monthAvailableReceived - fixed.fiorinoTotal,
    studioMonthProlabore: studio.monthProlabore + storeNow.withdrawal,
    reservePercent: 0.30,
  );
  final cash = budget.monthIncome - budget.spentToDate;
  final outlook = monthOutlook(
    now: now, dailyMin: 600, cashOnHand: cash, pendingFixed: budget.pendingFixed,
    weeklyBudget: budget.weeklyBudget, launchedToday: false,
  );
  return buildAiContext(
    now: now, finance: finance, fiorino: fiorino, studio: studio, store: store, storeNow: storeNow,
    fixed: fixed, budget: budget, cardTotal: 850, cashOnHand: cash, transferredToSavings: 0,
    reservePercent: 0.30, yearSaved: 300, dailyMin: 600, outlook: outlook,
  );
}

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  test('the AI context keeps Casa, Fiorino, Studio and Loja apart', () {
    final c = sampleContext();
    for (final section in ['=== CASA', '=== FIORINO', '=== STUDIO', '=== LOJA', '=== RESUMO DA CASA']) {
      expect(c, contains(section));
    }
    expect(c, contains('Seguro Fiorino')); // Fiorino fixed bill in the Fiorino block
    final casa = c.substring(c.indexOf('=== CASA'), c.indexOf('=== FIORINO'));
    expect(casa, isNot(contains('Seguro Fiorino')));
    expect(casa, isNot(contains('Aluguel da sala')));
    expect(c, contains('Fiado em aberto'));
    expect(c, contains('Lalamove'));
    // Saved for the prompt evaluation (not part of the app).
    File('build/ai_context_sample.txt')
      ..createSync(recursive: true)
      ..writeAsStringSync(c);
  });
}
