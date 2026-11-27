import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../theme/app_theme.dart';

export 'ui_layout.dart';

// Shared building blocks of the MultiSynk design system.
// Rule of thumb: only top-level groups are [Panel]s; rows inside a panel stay flat.

class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final Color color;
  final VoidCallback? onTap;

  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpace.lg),
    this.borderColor,
    this.color = AppColors.surface,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final box = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppRadius.panel),
        border: Border.all(color: borderColor ?? AppColors.surfaceBorder),
      ),
      child: child,
    );
    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.panel),
        onTap: onTap,
        child: box,
      ),
    );
  }
}

/// Title row of a panel: icon, title, optional subtitle and a trailing action.
class PanelHeader extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final Color? subtitleColor;
  final Widget? trailing;

  const PanelHeader({
    super.key,
    required this.icon,
    required this.title,
    this.iconColor = AppColors.textSecondary,
    this.subtitle,
    this.subtitleColor,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 18, color: iconColor),
        ),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppText.section()),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!, style: AppText.body(size: 12, color: subtitleColor ?? AppColors.textMuted)),
              ],
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

enum Tone { neutral, accent, good, warn, bad, info }

Color toneColor(Tone t) => switch (t) {
      Tone.neutral => AppColors.textSecondary,
      Tone.accent => AppColors.primaryLight,
      Tone.good => AppColors.success,
      Tone.warn => AppColors.warning,
      Tone.bad => AppColors.danger,
      Tone.info => AppColors.accent,
    };

/// Small pill that states a status in words (+ optional icon). Never color alone.
class StatusChip extends StatelessWidget {
  final String label;
  final Tone tone;
  final IconData? icon;
  final VoidCallback? onTap;

  const StatusChip({super.key, required this.label, this.tone = Tone.neutral, this.icon, this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = toneColor(tone);
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: c.withOpacity(0.12),
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(color: c.withOpacity(0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: c),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.figure(size: 11.5, color: c, weight: FontWeight.w700)),
          ),
        ],
      ),
    );
    return onTap == null ? chip : GestureDetector(onTap: onTap, child: chip);
  }
}

/// Wall-calendar style date: weekday on top, big day, month below.
class DateTile extends StatelessWidget {
  final DateTime date;
  final Tone tone;
  final double width;

  const DateTile({super.key, required this.date, this.tone = Tone.neutral, this.width = 46});

  @override
  Widget build(BuildContext context) {
    final c = toneColor(tone);
    String clean(String s) => s.replaceAll('.', '').toUpperCase();
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(
        color: tone == Tone.neutral ? AppColors.surfaceLight : c.withOpacity(0.12),
        borderRadius: BorderRadius.circular(AppRadius.tile),
        border: Border.all(color: tone == Tone.neutral ? AppColors.surfaceBorder : c.withOpacity(0.35)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(clean(DateFormat('EEE', 'pt_BR').format(date)),
              style: AppText.label(size: 8.5, color: tone == Tone.neutral ? AppColors.textMuted : c)),
          Text(DateFormat('dd').format(date),
              style: AppText.money(17, color: tone == Tone.neutral ? AppColors.textPrimary : c, weight: FontWeight.w700)),
          Text(clean(DateFormat('MMM', 'pt_BR').format(date)),
              style: AppText.label(size: 8.5, color: tone == Tone.neutral ? AppColors.textMuted : c)),
        ],
      ),
    );
  }
}

/// Tone for a due date: overdue/≤2 days bad, ≤7 warn, else neutral.
Tone dueTone(int days) => days <= 2 ? Tone.bad : days <= 7 ? Tone.warn : Tone.neutral;

class MeterSegment {
  final String label;
  final double value;
  final Color color;
  const MeterSegment(this.label, this.value, this.color);
}

/// Horizontal stacked bar (one scale, 2px surface gaps, rounded outer ends) with a legend
/// that names every segment and its value, so identity never depends on color alone.
class MonthMeter extends StatelessWidget {
  final List<MeterSegment> segments;
  final NumberFormat fmt;
  final double height;

  const MonthMeter({super.key, required this.segments, required this.fmt, this.height = 10});

  @override
  Widget build(BuildContext context) {
    final visible = segments.where((s) => s.value > 0).toList();
    final total = visible.fold(0.0, (s, e) => s + e.value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(height / 2),
          child: SizedBox(
            height: height,
            child: total <= 0
                ? Container(color: AppColors.surfaceLight)
                : Row(
                    children: [
                      for (var i = 0; i < visible.length; i++) ...[
                        if (i > 0) const SizedBox(width: 2),
                        Expanded(
                          // Flex in basis points keeps tiny segments visible but proportional.
                          flex: ((visible[i].value / total) * 10000).round().clamp(1, 10000),
                          child: Container(color: visible[i].color),
                        ),
                      ],
                    ],
                  ),
          ),
        ),
        const SizedBox(height: AppSpace.md),
        Wrap(
          spacing: AppSpace.lg,
          runSpacing: AppSpace.sm,
          children: [
            for (final s in segments)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: s.color, borderRadius: BorderRadius.circular(2)),
                  ),
                  const SizedBox(width: 6),
                  Text('${s.label} ', style: AppText.body(size: 12)),
                  Text(fmt.format(s.value), style: AppText.figure(size: 12)),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

/// Seven dots Monday..Sunday: past days filled, today ringed. Shows how much week is left.
class WeekStrip extends StatelessWidget {
  final DateTime now;
  const WeekStrip({super.key, required this.now});

  @override
  Widget build(BuildContext context) {
    const letters = ['S', 'T', 'Q', 'Q', 'S', 'S', 'D'];
    final today = now.weekday; // 1..7
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var d = 1; d <= 7; d++)
          Padding(
            padding: EdgeInsets.only(left: d == 1 ? 0 : 5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: d < today
                        ? AppColors.textMuted
                        : d == today
                            ? AppColors.primary
                            : Colors.transparent,
                    border: Border.all(
                      color: d == today ? AppColors.primaryLight : AppColors.textMuted,
                      width: d == today ? 2 : 1,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Text(letters[d - 1],
                    style: AppText.label(size: 8.5, color: d == today ? AppColors.primaryLight : AppColors.textMuted)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Round icon button used in screen headers.
class HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final Color color;
  final String tooltip;

  const HeaderIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    required this.tooltip,
    this.color = AppColors.textSecondary,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.surface,
        shape: const CircleBorder(side: BorderSide(color: AppColors.surfaceBorder)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 40, height: 40, child: Icon(icon, size: 19, color: color)),
        ),
      ),
    );
  }
}
