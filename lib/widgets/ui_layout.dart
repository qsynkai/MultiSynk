import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../theme/app_theme.dart';
import 'ui.dart';

// Layout-level building blocks shared by every screen (headers, rows, stats, sheets).

/// Screen title row: display title, one line of context and an optional primary action.
class ScreenHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? action;
  final Widget? leading;

  const ScreenHeader({super.key, required this.title, this.subtitle, this.action, this.leading});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.xl, AppSpace.gutter, 0),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: AppSpace.md)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.title(), maxLines: 1, overflow: TextOverflow.ellipsis),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!,
                      style: AppText.body(size: 13, color: AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ],
            ),
          ),
          if (action != null) ...[const SizedBox(width: AppSpace.md), action!],
        ],
      ),
    );
  }
}

/// Pill-shaped button. [primary] = filled (one per screen), otherwise a quiet outline.
class PillButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool primary;
  final Color? color;

  const PillButton({super.key, required this.label, this.icon, this.onTap, this.primary = true, this.color});

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.primary;
    final fg = primary ? const Color(0xFF0D1114) : c;
    return Material(
      color: primary ? c : Colors.transparent,
      shape: StadiumBorder(side: primary ? BorderSide.none : BorderSide(color: c.withOpacity(0.45))),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: 16, color: fg), const SizedBox(width: 6)],
              Text(label, style: AppText.body(size: 13, color: fg, weight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Segmented control around a [TabBar]: one rounded track, the active segment raised.
class SegmentedTabs extends StatelessWidget {
  final TabController controller;
  final List<String> labels;
  final bool scrollable;

  const SegmentedTabs({super.key, required this.controller, required this.labels, this.scrollable = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(color: AppColors.surfaceBorder),
      ),
      child: TabBar(
        controller: controller,
        isScrollable: scrollable,
        tabAlignment: scrollable ? TabAlignment.start : TabAlignment.fill,
        indicator: BoxDecoration(
          color: AppColors.surfaceLight,
          borderRadius: BorderRadius.circular(AppRadius.chip),
          border: Border.all(color: AppColors.surfaceBorder),
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        labelColor: AppColors.textPrimary,
        unselectedLabelColor: AppColors.textMuted,
        labelStyle: AppText.body(size: 12.5, color: AppColors.textPrimary, weight: FontWeight.w800),
        unselectedLabelStyle: AppText.body(size: 12.5, weight: FontWeight.w600),
        labelPadding: const EdgeInsets.symmetric(horizontal: 10),
        splashBorderRadius: BorderRadius.circular(AppRadius.chip),
        tabs: [for (final l in labels) Tab(height: 34, text: l)],
      ),
    );
  }
}

/// Square icon badge used at the start of list rows.
class IconTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;

  const IconTile({super.key, required this.icon, required this.color, this.size = 38});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withOpacity(0.13),
        borderRadius: BorderRadius.circular(AppRadius.tile),
        border: Border.all(color: color.withOpacity(0.22)),
      ),
      child: Icon(icon, color: color, size: size * 0.47),
    );
  }
}

/// Standard list row: leading badge, title, detail line, trailing value/control.
class ListRow extends StatelessWidget {
  final Widget leading;
  final String title;
  final String? detail;
  final Color? detailColor;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool muted;

  const ListRow({
    super.key,
    required this.leading,
    required this.title,
    this.detail,
    this.detailColor,
    this.trailing,
    this.onTap,
    this.muted = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            leading,
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body(
                        size: 14,
                        color: muted ? AppColors.textMuted : AppColors.textPrimary,
                        weight: FontWeight.w600,
                      ).copyWith(decoration: muted ? TextDecoration.lineThrough : null)),
                  if (detail != null && detail!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(detail!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.body(size: 11.5, color: detailColor ?? AppColors.textMuted)),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: AppSpace.sm), trailing!],
          ],
        ),
      ),
    );
  }
}

/// Signed money for lists: income in green with "+", expense in primary text with "−".
class AmountText extends StatelessWidget {
  final double value;
  final bool income;
  final NumberFormat fmt;
  final double size;
  final bool muted;

  const AmountText(
      {super.key, required this.value, required this.income, required this.fmt, this.size = 14, this.muted = false});

  @override
  Widget build(BuildContext context) {
    return Text(
      '${income ? '+' : '−'} ${fmt.format(value)}',
      style: AppText.figure(
        size: size,
        color: muted ? AppColors.textMuted : (income ? AppColors.success : AppColors.textPrimary),
      ),
    );
  }
}

/// Uppercase group label with an optional value on the right (e.g. a day and its total).
class GroupLabel extends StatelessWidget {
  final String label;
  final String? trailing;
  final Color? color;

  const GroupLabel(this.label, {super.key, this.trailing, this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, AppSpace.lg, 4, AppSpace.xs),
      child: Row(
        children: [
          Expanded(child: Text(label.toUpperCase(), style: AppText.label(color: color ?? AppColors.textMuted))),
          if (trailing != null) Text(trailing!, style: AppText.figure(size: 11.5, color: AppColors.textMuted)),
        ],
      ),
    );
  }
}

/// Labelled number for summary rows.
class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final String? caption;

  const StatTile({super.key, required this.label, required this.value, this.color = AppColors.textPrimary, this.caption});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 4),
          child: Text(label.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.label(size: 9.5)),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, maxLines: 1, style: AppText.money(17, color: color)),
        ),
        if (caption != null) ...[
          const SizedBox(height: 2),
          Text(caption!,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.body(size: 11, color: AppColors.textMuted)),
        ],
      ],
    );
  }
}

/// A row of [StatTile]s inside one panel, separated by hairlines.
class StatRow extends StatelessWidget {
  final List<StatTile> stats;
  const StatRow({super.key, required this.stats});

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: 14),
      child: IntrinsicHeight(
        child: Row(
          children: [
            for (var i = 0; i < stats.length; i++) ...[
              if (i > 0) const VerticalDivider(width: 24, thickness: 1, color: AppColors.surfaceBorder),
              Expanded(child: stats[i]),
            ],
          ],
        ),
      ),
    );
  }
}

/// Centered empty state: what will appear here and how to add the first one.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String hint;

  const EmptyState({super.key, required this.icon, required this.title, required this.hint});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppColors.surface,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.surfaceBorder),
              ),
              child: Icon(icon, color: AppColors.textMuted, size: 26),
            ),
            const SizedBox(height: AppSpace.md),
            Text(title, textAlign: TextAlign.center, style: AppText.section(color: AppColors.textSecondary)),
            const SizedBox(height: 4),
            Text(hint, textAlign: TextAlign.center, style: AppText.body(size: 12.5, color: AppColors.textMuted)),
          ],
        ),
      ),
    );
  }
}

/// Two-to-four option toggle (Despesa / Receita, Casa / Studio …).
class SegmentedChoice<T> extends StatelessWidget {
  final List<(T, String, IconData?, Color)> options;
  final T selected;
  final ValueChanged<T> onChanged;

  const SegmentedChoice({super.key, required this.options, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(width: AppSpace.sm),
          Expanded(child: _option(options[i])),
        ],
      ],
    );
  }

  Widget _option((T, String, IconData?, Color) o) {
    final (value, label, icon, color) = o;
    final on = value == selected;
    return Material(
      color: on ? color.withOpacity(0.14) : AppColors.surfaceLight,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.control),
        side: BorderSide(color: on ? color.withOpacity(0.6) : AppColors.surfaceBorder),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.control),
        onTap: () => onChanged(value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[Icon(icon, size: 16, color: on ? color : AppColors.textMuted), const SizedBox(width: 6)],
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.body(size: 13, color: on ? color : AppColors.textMuted, weight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Title block for bottom sheets (with grab handle).
class SheetTitle extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const SheetTitle(this.title, {super.key, this.subtitle, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.lg),
      child: Column(
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: AppSpace.md),
              decoration: BoxDecoration(color: AppColors.surfaceBorder, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppText.title(size: 18)),
                    if (subtitle != null) Text(subtitle!, style: AppText.body(size: 12.5, color: AppColors.textMuted)),
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
        ],
      ),
    );
  }
}

/// Thin horizontal progress (e.g. "3 de 5 pagas").
class ProgressLine extends StatelessWidget {
  final double value; // 0..1
  final Color color;
  const ProgressLine({super.key, required this.value, this.color = AppColors.primary});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: LinearProgressIndicator(
        value: value.isNaN ? 0 : value.clamp(0.0, 1.0),
        minHeight: 6,
        backgroundColor: AppColors.surfaceLight,
        valueColor: AlwaysStoppedAnimation(color),
      ),
    );
  }
}

/// Human day label for grouped lists: "Hoje", "Ontem", "Amanhã" or "Seg, 24/11".
String dayGroupLabel(DateTime d, DateTime now) {
  final day = DateTime(d.year, d.month, d.day);
  final today = DateTime(now.year, now.month, now.day);
  final diff = day.difference(today).inDays;
  if (diff == 0) return 'Hoje';
  if (diff == -1) return 'Ontem';
  if (diff == 1) return 'Amanhã';
  final s = DateFormat(day.year == today.year ? "EEE, dd/MM" : "EEE, dd/MM/yy", 'pt_BR').format(day).replaceAll('.', '');
  return s[0].toUpperCase() + s.substring(1);
}
