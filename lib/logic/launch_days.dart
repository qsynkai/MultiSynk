import '../models/fiorino_entry.dart';
import '../models/store.dart';
import '../models/studio_entry.dart';
import '../models/transaction.dart';
import '../models/week_item.dart';

/// Days that had at least one launch (lançamento): a Finance entry typed by someone, a
/// Fiorino day, a Studio entry or a Loja sale. Automatic rows (fixed bills applied by the
/// app, Studio card mirrors) don't count — they are not someone remembering to launch.
Set<DateTime> launchDays({
  List<Transaction> transactions = const [],
  List<FiorinoEntry> fiorino = const [],
  List<StudioEntry> studio = const [],
  List<StoreSale> sales = const [],
}) {
  return {
    for (final t in transactions)
      if (!t.id.startsWith('fe-') && t.studioEntryId == null) dayOnly(t.date),
    for (final e in fiorino) dayOnly(e.date),
    for (final e in studio) dayOnly(e.date),
    for (final s in sales) dayOnly(s.date),
  };
}

/// Consecutive days with launches ending today — or yesterday, while today is still open.
int launchStreak(Set<DateTime> days, DateTime now) {
  var d = dayOnly(now);
  if (!days.contains(d)) d = d.subtract(const Duration(days: 1));
  var n = 0;
  while (days.contains(d)) {
    n++;
    d = d.subtract(const Duration(days: 1));
  }
  return n;
}
