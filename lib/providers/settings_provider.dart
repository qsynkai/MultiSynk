import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Share of the month's income that "posso gastar" always keeps aside (0.15 = 15%).
/// Saved on this device.
class ReservePercentNotifier extends StateNotifier<double> {
  static const _key = 'reserve_percent';
  static const defaultPercent = 0.15;
  static const options = [0.0, 0.05, 0.10, 0.15, 0.20, 0.25, 0.30];

  ReservePercentNotifier() : super(defaultPercent) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final v = prefs.getDouble(_key);
      if (v != null) state = v;
    } catch (_) {}
  }

  Future<void> set(double value) async {
    state = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_key, value);
    } catch (_) {}
  }
}

final reservePercentProvider = StateNotifierProvider<ReservePercentNotifier, double>(
  (ref) => ReservePercentNotifier(),
);
