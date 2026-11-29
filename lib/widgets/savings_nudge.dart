import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../providers/savings_provider.dart';
import '../theme/app_theme.dart';
import 'ui.dart';

/// Shown right after money is launched (Fiorino day, Studio revenue, income): confirms the
/// launch and says how much should go to the savings box ("caixinha") now.
Future<void> showSavingsNudge(BuildContext context, WidgetRef ref, {bool afterLaunch = true}) async {
  // Let the providers reload with the new entry before reading the month's numbers.
  if (afterLaunch) await Future<void>.delayed(const Duration(milliseconds: 350));
  if (!context.mounted) return;
  final fmt = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
  await showModalBottomSheet(
    context: context,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => Consumer(builder: (ctx, ref, _) {
      final s = ref.watch(savingsDueProvider);
      final due = s.due;
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              IconTile(icon: due > 0 ? Icons.savings_rounded : Icons.check_circle_rounded, color: AppColors.success, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(afterLaunch ? 'Lançamento feito ✓' : 'Caixinha do mês', style: AppText.title(size: 18)),
                  Text(due > 0 ? 'Hora de abastecer a caixinha' : 'Caixinha do mês em dia',
                      style: AppText.body(size: 13, color: AppColors.textMuted)),
                ]),
              ),
            ]),
            const SizedBox(height: 16),
            if (due > 0) ...[
              Text('TRANSFIRA AGORA', style: AppText.label()),
              Text(fmt.format(due), style: AppText.money(32, weight: FontWeight.w700, color: AppColors.success)),
              const SizedBox(height: 4),
            ],
            Text(
              'Guardar este mês ${fmt.format(s.target)} · já na caixinha ${fmt.format(s.transferred)}',
              style: AppText.body(size: 12.5, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 4),
            ProgressLine(value: s.target <= 0 ? 1 : (s.transferred / s.target).clamp(0.0, 1.0), color: AppColors.success),
            const SizedBox(height: 18),
            if (due > 0) ...[
              ElevatedButton.icon(
                onPressed: () {
                  ref.read(savingsProvider.notifier).add(due);
                  Navigator.pop(ctx);
                  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                    SnackBar(content: Text('${fmt.format(due)} registrados na caixinha')),
                  );
                },
                style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: AppColors.success),
                icon: const Icon(Icons.check_rounded),
                label: Text('Já transferi ${fmt.format(due)}'),
              ),
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Depois')),
            ] else
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx),
                style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                child: const Text('Ok'),
              ),
          ],
        ),
      );
    }),
  );
}
