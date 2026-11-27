import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../theme/app_theme.dart';
import 'ui.dart';

/// "‹ 24–30 nov ›" navigator used by Fiorino and Studio (week or month).
class PeriodNavigator extends StatelessWidget {
  final String label;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;

  const PeriodNavigator({super.key, required this.label, this.onPrev, this.onNext});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(color: AppColors.surfaceBorder),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Anterior',
            visualDensity: VisualDensity.compact,
            onPressed: onPrev,
            icon: Icon(Icons.chevron_left_rounded, color: onPrev == null ? AppColors.surfaceBorder : AppColors.textSecondary),
          ),
          Expanded(
            child: Text(label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.body(size: 13, color: AppColors.textPrimary, weight: FontWeight.w700)),
          ),
          IconButton(
            tooltip: 'Próximo',
            visualDensity: VisualDensity.compact,
            onPressed: onNext,
            icon: Icon(Icons.chevron_right_rounded, color: onNext == null ? AppColors.surfaceBorder : AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// Month name label in the same frame as [PeriodNavigator] (no navigation).
String monthTitle(DateTime month) {
  final s = DateFormat('MMMM yyyy', 'pt_BR').format(month);
  return s[0].toUpperCase() + s.substring(1);
}

/// Sunday reminder: how much goes to each pot this week, and the total to deposit.
class DepositBanner extends StatelessWidget {
  final List<(String, double, Color)> items;
  final double total;
  final NumberFormat fmt;
  final Color color;

  const DepositBanner({super.key, required this.items, required this.total, required this.fmt, required this.color});

  @override
  Widget build(BuildContext context) {
    return Panel(
      borderColor: color.withOpacity(0.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PanelHeader(
            icon: Icons.savings_rounded,
            iconColor: color,
            title: 'Fechamento da semana',
            subtitle: 'Hoje é domingo: hora de separar o dinheiro dos cofrinhos.',
          ),
          const SizedBox(height: AppSpace.md),
          for (final (label, value, c) in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Container(width: 8, height: 8, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2))),
                  const SizedBox(width: 8),
                  Expanded(child: Text(label, style: AppText.body())),
                  Text(fmt.format(value), style: AppText.figure(size: 13)),
                ],
              ),
            ),
          const Divider(height: 18),
          Row(
            children: [
              Expanded(child: Text('TOTAL A SEPARAR', style: AppText.label(color: color))),
              Text(fmt.format(total), style: AppText.money(17, color: color)),
            ],
          ),
        ],
      ),
    );
  }
}
