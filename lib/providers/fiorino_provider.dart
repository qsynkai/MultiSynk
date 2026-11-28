import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../database/database_helper.dart';
import '../models/fiorino_entry.dart';

class FiorinoState {
  final List<FiorinoEntry> entries;
  final FiorinoConfig config;
  final bool isLoading;

  const FiorinoState({
    this.entries = const [],
    this.config = const FiorinoConfig(),
    this.isLoading = false,
  });

  // Totais gerais
  double get totalEarned         => entries.fold(0, (s, e) => s + e.amount);
  double get totalToSafety       => entries.fold(0, (s, e) => s + e.toSafety);
  double get totalToMaintenance  => entries.fold(0, (s, e) => s + e.toMaintenance);
  double get totalToFuel         => entries.fold(0, (s, e) => s + e.toFuel);
  double get totalAvailable      => entries.fold(0, (s, e) => s + e.available);

  // Totais do mês atual
  List<FiorinoEntry> get thisMonthEntries {
    final now = DateTime.now();
    return entries.where((e) => e.date.year == now.year && e.date.month == now.month).toList();
  }

  double get monthEarned        => thisMonthEntries.fold(0, (s, e) => s + e.amount);
  double get monthToSafety      => thisMonthEntries.fold(0, (s, e) => s + e.toSafety);
  double get monthToMaintenance => thisMonthEntries.fold(0, (s, e) => s + e.toMaintenance);
  double get monthToFuel        => thisMonthEntries.fold(0, (s, e) => s + e.toFuel);
  double get monthAvailable     => thisMonthEntries.fold(0, (s, e) => s + e.available);

  // ── Dinheiro que já entrou (a prazo só conta depois de sacar) ──────────────
  /// Parte "livre" que já está no bolso neste mês: o que entrou no dia (pelo mês do
  /// trabalho) + valores a prazo sacados neste mês. É o que entra no "posso gastar".
  double get monthAvailableReceived => availableReceivedIn(DateTime.now());

  /// Same as [monthAvailableReceived] for any month.
  double availableReceivedIn(DateTime month) {
    bool inMonth(DateTime d) => d.year == month.year && d.month == month.month;
    var total = 0.0;
    for (final e in entries) {
      if (e.amount <= 0) continue;
      final freeShare = e.available / e.amount;
      if (inMonth(e.date)) total += e.receivedOnDay * freeShare;
      if (e.hasPending && e.receivedAt != null && inMonth(e.receivedAt!)) total += e.pendingAmount * freeShare;
    }
    return total;
  }

  /// Valores a prazo ainda não sacados.
  List<FiorinoEntry> get openPending =>
      entries.where((e) => e.isPendingOpen).toList()
        ..sort((a, b) => (a.availableOn ?? a.date).compareTo(b.availableOn ?? b.date));
  double get pendingTotal => openPending.fold(0.0, (s, e) => s + e.pendingAmount);

  double receivedIn(List<FiorinoEntry> list) => list.fold(0.0, (s, e) => s + e.receivedOnDay);
  double pendingIn(List<FiorinoEntry> list) => list.fold(0.0, (s, e) => s + e.pendingAmount);

  // Totais da semana (weekStart = segunda-feira da semana)
  List<FiorinoEntry> weekEntries(DateTime weekStart) {
    final weekEnd = weekStart.add(const Duration(days: 7));
    return entries.where((e) {
      final d = DateTime(e.date.year, e.date.month, e.date.day);
      return !d.isBefore(weekStart) && d.isBefore(weekEnd);
    }).toList();
  }

  double weekEarned(DateTime ws)        => weekEntries(ws).fold(0, (s, e) => s + e.amount);
  double weekToSafety(DateTime ws)      => weekEntries(ws).fold(0, (s, e) => s + e.toSafety);
  double weekToMaintenance(DateTime ws) => weekEntries(ws).fold(0, (s, e) => s + e.toMaintenance);
  double weekToFuel(DateTime ws)        => weekEntries(ws).fold(0, (s, e) => s + e.toFuel);
  double weekAvailable(DateTime ws)     => weekEntries(ws).fold(0, (s, e) => s + e.available);

  // Entrada de hoje
  FiorinoEntry? get todayEntry {
    final today = DateTime.now();
    try {
      return entries.firstWhere(
        (e) => e.date.year == today.year && e.date.month == today.month && e.date.day == today.day,
      );
    } catch (_) {
      return null;
    }
  }

  FiorinoState copyWith({
    List<FiorinoEntry>? entries,
    FiorinoConfig? config,
    bool? isLoading,
  }) => FiorinoState(
    entries: entries ?? this.entries,
    config: config ?? this.config,
    isLoading: isLoading ?? this.isLoading,
  );
}

class FiorinoNotifier extends StateNotifier<FiorinoState> {
  FiorinoNotifier() : super(const FiorinoState(isLoading: true)) {
    load();
  }

  Future<void> load() async {
    state = state.copyWith(isLoading: true);
    final entries = await DatabaseHelper.instance.getFiorinoEntries();
    final config = await DatabaseHelper.instance.getFiorinoConfig();
    state = FiorinoState(entries: entries, config: config);
  }

  Future<void> addEntry(double amount,
      {String? notes, DateTime? date, double? km, double? fuelSpent, double pendingAmount = 0, String? pendingSource, DateTime? availableOn}) async {
    final entry = FiorinoEntry(
      id: const Uuid().v4(),
      amount: amount,
      date: date ?? DateTime.now(),
      notes: notes,
      safetyPercent: state.config.safetyPercent,
      maintenancePercent: state.config.maintenancePercent,
      fuelPercent: state.config.fuelPercent,
      km: km,
      fuelSpent: fuelSpent,
      pendingAmount: pendingAmount,
      pendingSource: pendingAmount > 0 ? pendingSource : null,
      availableOn: pendingAmount > 0 ? availableOn : null,
    );
    await DatabaseHelper.instance.insertFiorinoEntry(entry);
    await load();
  }

  /// Saves changes to an existing entry (same id, so it upserts and syncs).
  Future<void> updateEntry(FiorinoEntry entry) async {
    await DatabaseHelper.instance.insertFiorinoEntry(entry);
    await load();
  }

  /// Marks every open a-prazo amount in [ids] as withdrawn now.
  Future<void> markWithdrawn(List<String> ids, {DateTime? when}) async {
    final at = when ?? DateTime.now();
    for (final e in state.entries.where((e) => ids.contains(e.id) && e.isPendingOpen)) {
      await DatabaseHelper.instance.insertFiorinoEntry(e.copyWith(receivedAt: at));
    }
    await load();
  }

  Future<void> deleteEntry(String id) async {
    await DatabaseHelper.instance.deleteFiorinoEntry(id);
    await load();
  }

  Future<void> updateConfig(FiorinoConfig config) async {
    await DatabaseHelper.instance.saveFiorinoConfig(config);
    state = state.copyWith(config: config);
  }
}

final fiorinoProvider = StateNotifierProvider<FiorinoNotifier, FiorinoState>(
  (ref) => FiorinoNotifier(),
);
