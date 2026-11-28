import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database_helper.dart';

/// Share of the month's leftover (income − fixed bills) that "posso gastar" always keeps
/// aside for financial progress (0.30 = 30%). Stored in the household settings, so both
/// phones use the same value.
class ReservePercentNotifier extends StateNotifier<double> {
  static const defaultPercent = 0.30;
  static const options = [0.0, 0.10, 0.20, 0.30, 0.40, 0.50];

  ReservePercentNotifier() : super(defaultPercent) {
    load();
  }

  Future<void> load() async {
    try {
      final v = await DatabaseHelper.instance.getReservePercent();
      if (v != null && mounted) state = v;
    } catch (_) {}
  }

  Future<void> set(double value) async {
    state = value;
    try {
      await DatabaseHelper.instance.saveReservePercent(value);
    } catch (_) {}
  }
}

final reservePercentProvider = StateNotifierProvider<ReservePercentNotifier, double>(
  (ref) => ReservePercentNotifier(),
);
