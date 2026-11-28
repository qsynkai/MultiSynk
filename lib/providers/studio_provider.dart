import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../database/database_helper.dart';
import '../models/studio_entry.dart';
import '../models/studio_config.dart';
import '../models/transaction.dart' show PaymentMethod;

class StudioState {
  /// Atendimento entries (revenue + its expenses, including shared ones). Loja-only
  /// expenses live in [storeExpenses] and never touch the pró-labore.
  final List<StudioEntry> entries;
  final List<StudioEntry> storeExpenses;
  final StudioConfig config;
  final bool isLoading;

  /// Share (0–1) of "compartilhado" expenses that the Loja pays.
  final double sharedToStore;

  const StudioState({
    this.entries = const [],
    this.storeExpenses = const [],
    this.config = const StudioConfig(),
    this.isLoading = false,
    this.sharedToStore = 0,
  });

  /// How much of an expense the atendimento carries.
  double expenseWeight(StudioEntry e) => e.isShared ? (1 - sharedToStore).clamp(0.0, 1.0) : 1.0;
  double _exp(Iterable<StudioEntry> list) =>
      list.where((e) => e.isExpense).fold(0.0, (s, e) => s + e.amount * expenseWeight(e));

  /// Loja expenses plus every shared expense (the Loja takes its part of those).
  List<StudioEntry> get storeAndSharedExpenses => [...storeExpenses, ...entries.where((e) => e.isExpense && e.isShared)];

  // ── Entradas do mês atual ───────────────────────────────────
  List<StudioEntry> get thisMonthEntries {
    final now = DateTime.now();
    return entries.where((e) => e.date.year == now.year && e.date.month == now.month).toList();
  }

  double get monthRevenue  => thisMonthEntries.where((e) => e.isRevenue).fold(0, (s, e) => s + e.amount);
  double get monthExpenses => _exp(thisMonthEntries);
  double get monthProfit   => monthRevenue - monthExpenses;

  // ── Cofrinhos — calculados sobre o faturamento bruto do mês ─
  double get monthToSafety  => monthRevenue * config.safetyPercent;
  double get monthToSavings => monthRevenue * config.savingsPercent;
  double get monthAvailable => monthRevenue * config.availablePercent - monthExpenses;
  double get monthProlabore => monthAvailable.clamp(0.0, double.infinity);

  /// Pró-labore of any month (revenue × available % − atendimento expenses), never negative.
  double prolaboreIn(DateTime month) {
    final list = entries.where((e) => e.date.year == month.year && e.date.month == month.month);
    final revenue = list.where((e) => e.isRevenue).fold(0.0, (s, e) => s + e.amount);
    return (revenue * config.availablePercent - _exp(list)).clamp(0.0, double.infinity);
  }

  // ── Totais históricos ────────────────────────────────────────
  double get totalRevenue  => entries.where((e) => e.isRevenue).fold(0, (s, e) => s + e.amount);
  double get totalExpenses => _exp(entries);

  double get totalToSafety  => totalRevenue * config.safetyPercent;
  double get totalToSavings => totalRevenue * config.savingsPercent;

  // ── Totais da semana ─────────────────────────────────────────
  List<StudioEntry> weekEntries(DateTime weekStart) {
    final weekEnd = weekStart.add(const Duration(days: 7));
    return entries.where((e) {
      final d = DateTime(e.date.year, e.date.month, e.date.day);
      return !d.isBefore(weekStart) && d.isBefore(weekEnd);
    }).toList();
  }

  double weekRevenue(DateTime ws)  => weekEntries(ws).where((e) => e.isRevenue).fold(0, (s, e) => s + e.amount);
  double weekExpenses(DateTime ws) => _exp(weekEntries(ws));
  double weekToSafety(DateTime ws)  => weekRevenue(ws) * config.safetyPercent;
  double weekToSavings(DateTime ws) => weekRevenue(ws) * config.savingsPercent;
  double weekProlabore(DateTime ws) => (weekRevenue(ws) * config.availablePercent - weekExpenses(ws)).clamp(0.0, double.infinity);

  // ── Filtros de lista ─────────────────────────────────────────
  List<StudioEntry> get revenueEntries => entries.where((e) => e.isRevenue).toList();
  List<StudioEntry> get expenseEntries => entries.where((e) => e.isExpense).toList();

  bool get hasTodayRevenue {
    final today = DateTime.now();
    return entries.any((e) =>
        e.isRevenue &&
        e.date.year == today.year &&
        e.date.month == today.month &&
        e.date.day == today.day);
  }

  double get todayRevenue {
    final today = DateTime.now();
    return entries
        .where((e) =>
            e.isRevenue &&
            e.date.year == today.year &&
            e.date.month == today.month &&
            e.date.day == today.day)
        .fold(0, (s, e) => s + e.amount);
  }

  StudioState copyWith({
    List<StudioEntry>? entries,
    StudioConfig? config,
    bool? isLoading,
  }) => StudioState(
    entries: entries ?? this.entries,
    storeExpenses: storeExpenses,
    config:  config  ?? this.config,
    isLoading: isLoading ?? this.isLoading,
    sharedToStore: sharedToStore,
  );
}

class StudioNotifier extends StateNotifier<StudioState> {
  StudioNotifier() : super(const StudioState(isLoading: true)) {
    load();
  }

  Future<void> load() async {
    state = state.copyWith(isLoading: true);
    final all = await DatabaseHelper.instance.getStudioEntries();
    final config  = await DatabaseHelper.instance.getStudioConfig();
    final store = await DatabaseHelper.instance.getStoreConfig();
    state = StudioState(
      entries: [for (final e in all) if (!e.isStore) e],
      storeExpenses: [for (final e in all) if (e.isStore) e],
      config: config,
      sharedToStore: store.sharedPercent,
    );
  }

  Future<void> updateConfig(StudioConfig config) async {
    await DatabaseHelper.instance.saveStudioConfig(config);
    state = state.copyWith(config: config);
  }

  Future<void> addEntry({
    String? id,
    required double amount,
    required String type,
    required String description,
    String? category,
    DateTime? date,
    String? notes,
    PaymentMethod? paymentMethod,
    String? cardId,
    int installments = 1,
    int installmentNumber = 1,
    String? installmentGroupId,
    String? business,
  }) async {
    final entry = StudioEntry(
      id: id ?? const Uuid().v4(),
      amount: amount,
      type: type,
      description: description,
      category: category,
      date: date ?? DateTime.now(),
      notes: notes,
      paymentMethod: paymentMethod,
      cardId: cardId,
      installments: installments,
      installmentNumber: installmentNumber,
      installmentGroupId: installmentGroupId,
      business: business,
    );
    await DatabaseHelper.instance.insertStudioEntry(entry);
    await load();
  }

  /// Edits an entry in place (and its card-bill mirror in Finance).
  Future<void> updateEntry(StudioEntry entry) async {
    await DatabaseHelper.instance.updateStudioEntry(entry);
    await load();
  }

  Future<void> deleteEntry(String id) async {
    await DatabaseHelper.instance.deleteStudioEntry(id);
    await load();
  }
}

final studioProvider = StateNotifierProvider<StudioNotifier, StudioState>(
  (ref) => StudioNotifier(),
);
