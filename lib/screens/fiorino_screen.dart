import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../theme/app_theme.dart';
import '../widgets/ui.dart';
import '../widgets/period_widgets.dart';
import '../providers/fiorino_provider.dart';
import '../models/fiorino_entry.dart';
import '../logic/money.dart';

class FiorinoScreen extends ConsumerStatefulWidget {
  const FiorinoScreen({super.key});

  @override
  ConsumerState<FiorinoScreen> createState() => _FiorinoScreenState();
}

class _FiorinoScreenState extends ConsumerState<FiorinoScreen> {
  String _viewMode = 'semana';
  late DateTime _selectedWeekStart;

  @override
  void initState() {
    super.initState();
    _selectedWeekStart = _startOfWeek(DateTime.now());
  }

  DateTime _startOfWeek(DateTime d) {
    final day = DateTime(d.year, d.month, d.day);
    return day.subtract(Duration(days: day.weekday - 1)); // segunda-feira
  }

  bool get _isCurrentWeek => _selectedWeekStart == _startOfWeek(DateTime.now());
  bool get _isSunday => DateTime.now().weekday == DateTime.sunday;

  String get _weekLabel {
    final end = _selectedWeekStart.add(const Duration(days: 6));
    final mid = _selectedWeekStart.add(const Duration(days: 3));
    final weekNum = ((mid.day - 1) ~/ 7) + 1;
    final month = DateFormat('MMMM', 'pt_BR').format(mid);
    return 'Semana $weekNum de $month · ${DateFormat('dd/MM').format(_selectedWeekStart)}–${DateFormat('dd/MM').format(end)}';
  }

  void _prevWeek() => setState(() => _selectedWeekStart = _selectedWeekStart.subtract(const Duration(days: 7)));
  void _nextWeek() {
    final next = _selectedWeekStart.add(const Duration(days: 7));
    if (!next.isAfter(_startOfWeek(DateTime.now()))) {
      setState(() => _selectedWeekStart = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(fiorinoProvider);
    final fmt = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

    final isSemana = _viewMode == 'semana';
    final ws = _selectedWeekStart;

    final cofSafety      = isSemana ? state.weekToSafety(ws)      : state.monthToSafety;
    final cofMaintenance = isSemana ? state.weekToMaintenance(ws) : state.monthToMaintenance;
    final cofFuel        = isSemana ? state.weekToFuel(ws)        : state.monthToFuel;
    final cofAvailable   = isSemana ? state.weekAvailable(ws)     : state.monthAvailable;
    final displayEntries = isSemana ? state.weekEntries(ws)       : state.thisMonthEntries;
    final totalEarned    = isSemana ? state.weekEarned(ws)        : state.monthEarned;
    final days           = displayEntries.length;
    final avg            = days > 0 ? totalEarned / days : 0.0;

    final pots = [
      _Pot('Caixa de segurança', Icons.shield_rounded, _cSafety, state.config.safetyPercent, cofSafety, state.totalToSafety),
      _Pot('Manutenção', Icons.build_rounded, _cMaint, state.config.maintenancePercent, cofMaintenance, state.totalToMaintenance),
      _Pot('Combustível', Icons.local_gas_station_rounded, _cFuel, state.config.fuelPercent, cofFuel, state.totalToFuel),
      _Pot('Disponível', Icons.account_balance_wallet_rounded, _cFree, state.config.availablePercent, cofAvailable, state.totalAvailable),
    ];

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: ScreenHeader(
                leading: HeaderIconButton(
                  icon: Icons.arrow_back_rounded,
                  tooltip: 'Voltar',
                  onTap: () => Navigator.pop(context),
                ),
                title: 'Fiorino',
                subtitle: 'Trabalho · entradas diárias e cofrinhos',
                action: HeaderIconButton(
                  icon: Icons.tune_rounded,
                  tooltip: 'Percentuais dos cofrinhos',
                  onTap: () => _showConfigSheet(context, state.config),
                ),
              ),
            ),

            // Entrada do dia
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.lg, AppSpace.gutter, 0),
                child: _DailyEntryCard(state: state, fmt: fmt),
              ),
            ),

            // Período
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.lg, AppSpace.gutter, 0),
                child: Column(
                  children: [
                    SegmentedChoice<String>(
                      selected: _viewMode,
                      onChanged: (v) => setState(() => _viewMode = v),
                      options: const [
                        ('semana', 'Semana', Icons.view_week_rounded, AppColors.accent),
                        ('mes', 'Mês', Icons.calendar_month_rounded, AppColors.accent),
                      ],
                    ),
                    const SizedBox(height: AppSpace.sm),
                    isSemana
                        ? PeriodNavigator(label: _weekLabel, onPrev: _prevWeek, onNext: _isCurrentWeek ? null : _nextWeek)
                        : PeriodNavigator(label: monthTitle(DateTime.now())),
                  ],
                ),
              ),
            ),

            if (isSemana && _isCurrentWeek && _isSunday)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.md, AppSpace.gutter, 0),
                  child: DepositBanner(
                    fmt: fmt,
                    color: AppColors.accent,
                    total: cofSafety + cofMaintenance + cofFuel,
                    items: [
                      ('Caixa de segurança', cofSafety, _cSafety),
                      ('Manutenção', cofMaintenance, _cMaint),
                      ('Combustível', cofFuel, _cFuel),
                    ],
                  ),
                ),
              ),

            // Ganho do período + para onde foi
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.md, AppSpace.gutter, 0),
                child: Panel(
                  padding: const EdgeInsets.all(AppSpace.xl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(isSemana ? 'GANHO NA SEMANA' : 'GANHO NO MÊS', style: AppText.label()),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(fmt.format(totalEarned), style: AppText.money(34, weight: FontWeight.w700)),
                      ),
                      const SizedBox(height: 4),
                      Text('$days dia${days == 1 ? '' : 's'} trabalhado${days == 1 ? '' : 's'} · média ${fmt.format(avg)} por dia',
                          style: AppText.body(size: 12.5, color: AppColors.textMuted)),
                      const SizedBox(height: AppSpace.lg),
                      MonthMeter(
                        fmt: fmt,
                        segments: [for (final pot in pots) MeterSegment(pot.short, pot.period, pot.color)],
                      ),
                      const SizedBox(height: AppSpace.md),
                      const Divider(height: 1),
                      for (final pot in pots)
                        ListRow(
                          leading: IconTile(icon: pot.icon, color: pot.color, size: 34),
                          title: pot.label,
                          detail: '${(pot.percent * 100).toStringAsFixed(0)}% · acumulado ${fmt.format(pot.total)}',
                          trailing: Text(fmt.format(pot.period), style: AppText.figure(size: 14)),
                        ),
                    ],
                  ),
                ),
              ),
            ),

            // Histórico
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.sm, AppSpace.gutter, 0),
                child: GroupLabel(isSemana ? 'Entradas da semana' : 'Entradas do mês',
                    trailing: '${displayEntries.length} entrada${displayEntries.length == 1 ? '' : 's'}'),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
                child: displayEntries.isEmpty
                    ? Panel(child: Text('Nenhuma entrada no período', style: AppText.body()))
                    : Panel(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                        child: Column(children: [
                          for (var i = 0; i < displayEntries.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            _EntryHistoryTile(entry: displayEntries[i], fmt: fmt),
                          ],
                        ]),
                      ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      ),
    );
  }

  void _showConfigSheet(BuildContext context, FiorinoConfig config) {
    double safety = config.safetyPercent;
    double maintenance = config.maintenancePercent;
    double fuel = config.fuelPercent;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final available = ((1.0 - safety - maintenance - fuel) * 100).round();
          return Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Configurar percentuais', style: AppText.title(size: 17)),
                const SizedBox(height: 6),
                const Text('Defina quanto de cada entrada vai para cada cofrinho.', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                const SizedBox(height: 20),

                _PercentSlider(
                  label: 'Caixa de segurança',
                  color: AppColors.success,
                  icon: Icons.shield_rounded,
                  value: safety,
                  onChanged: (v) => setState(() => safety = v),
                ),
                const SizedBox(height: 16),
                _PercentSlider(
                  label: 'Manutenção Fiorino',
                  color: AppColors.accent,
                  icon: Icons.build_rounded,
                  value: maintenance,
                  onChanged: (v) => setState(() => maintenance = v),
                ),
                const SizedBox(height: 16),
                _PercentSlider(
                  label: 'Combustível',
                  color: AppColors.committed,
                  icon: Icons.local_gas_station_rounded,
                  value: fuel,
                  onChanged: (v) => setState(() => fuel = v),
                ),
                const SizedBox(height: 16),

                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: available < 0 ? AppColors.danger.withOpacity(0.1) : AppColors.primary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: available < 0 ? AppColors.danger.withOpacity(0.3) : AppColors.primary.withOpacity(0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.account_balance_wallet_rounded,
                        color: available < 0 ? AppColors.danger : AppColors.primary,
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Disponível: $available%',
                          style: TextStyle(
                            color: available < 0 ? AppColors.danger : AppColors.primary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (available < 0)
                        const Text('Reduz os %', style: TextStyle(color: AppColors.danger, fontSize: 12)),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: available < 0
                      ? null
                      : () {
                          ref.read(fiorinoProvider.notifier).updateConfig(
                            FiorinoConfig(safetyPercent: safety, maintenancePercent: maintenance, fuelPercent: fuel),
                          );
                          Navigator.pop(ctx);
                        },
                  style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  child: const Text('Salvar configuração'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _DailyEntryCard extends ConsumerWidget {
  final FiorinoState state;
  final NumberFormat fmt;

  const _DailyEntryCard({required this.state, required this.fmt});

  bool _isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = state.todayEntry;
    final hasEntry = today != null;
    final dayLabel = DateFormat('EEEE, dd/MM', 'pt_BR').format(DateTime.now());

    return Panel(
      padding: const EdgeInsets.all(AppSpace.lg),
      borderColor: hasEntry ? AppColors.success.withOpacity(0.4) : AppColors.accent.withOpacity(0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('HOJE · ${dayLabel.toUpperCase()}', style: AppText.label())),
              if (hasEntry) const StatusChip(label: 'Registrada', tone: Tone.good, icon: Icons.check_rounded),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          if (hasEntry) ...[
            Text(fmt.format(today.amount), style: AppText.money(30, weight: FontWeight.w700)),
            const SizedBox(height: AppSpace.md),
            MonthMeter(
              fmt: fmt,
              height: 8,
              segments: [
                MeterSegment('Seg.', today.toSafety, _cSafety),
                MeterSegment('Manut.', today.toMaintenance, _cMaint),
                MeterSegment('Comb.', today.toFuel, _cFuel),
                MeterSegment('Livre', today.available, _cFree),
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => showDialog(
                  context: context,
                  builder: (dlg) => AlertDialog(
                    title: const Text('Remover a entrada de hoje?'),
                    content: Text('${fmt.format(today.amount)} sai dos cofrinhos.', style: AppText.body()),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(dlg), child: const Text('Cancelar')),
                      TextButton(
                        onPressed: () {
                          Navigator.pop(dlg);
                          ref.read(fiorinoProvider.notifier).deleteEntry(today.id);
                        },
                        child: const Text('Remover', style: TextStyle(color: AppColors.danger)),
                      ),
                    ],
                  ),
                ),
                icon: const Icon(Icons.delete_outline_rounded, size: 16, color: AppColors.textMuted),
                label: Text('Remover', style: AppText.body(size: 12.5, color: AppColors.textMuted)),
              ),
            ),
          ] else ...[
            Text('Quanto entrou hoje?', style: AppText.title(size: 20)),
            const SizedBox(height: 4),
            Text('O valor é dividido automaticamente entre os cofrinhos.', style: AppText.body(size: 12.5, color: AppColors.textMuted)),
            const SizedBox(height: AppSpace.md),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _showAddEntry(context, ref),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Registrar entrada'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _showAddEntry(BuildContext context, WidgetRef ref) {
    final amountCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    DateTime selectedDate = DateTime.now();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final amount = parseMoney(amountCtrl.text) ?? 0;
          final safety = amount * state.config.safetyPercent;
          final maintenance = amount * state.config.maintenancePercent;
          final available = amount * state.config.availablePercent;
          final isToday = _isSameDay(selectedDate, DateTime.now());
          final dateLabel = isToday
              ? 'Hoje, ${DateFormat('dd/MM', 'pt_BR').format(selectedDate)}'
              : DateFormat("EEE, dd/MM", 'pt_BR').format(selectedDate);

          return Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('Entrada — Fiorino', style: AppText.title(size: 17)),
                    ),
                    GestureDetector(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: selectedDate,
                          firstDate: DateTime(2024),
                          lastDate: DateTime.now(),
                          builder: (c, child) => Theme(
                            data: ThemeData.dark().copyWith(colorScheme: const ColorScheme.dark(primary: AppColors.success)),
                            child: child!,
                          ),
                        );
                        if (picked != null) setState(() => selectedDate = picked);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: isToday ? AppColors.surfaceLight : AppColors.success.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isToday ? AppColors.surfaceBorder : AppColors.success.withOpacity(0.5),
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.calendar_today_rounded, size: 14, color: isToday ? AppColors.textMuted : AppColors.success),
                            const SizedBox(width: 6),
                            Text(dateLabel, style: TextStyle(color: isToday ? AppColors.textSecondary : AppColors.success, fontSize: 13, fontWeight: FontWeight.w500)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: amountCtrl,
                  style: const TextStyle(color: AppColors.textPrimary, fontSize: 28, fontWeight: FontWeight.w700),
                  decoration: const InputDecoration(
                    labelText: 'Quanto entrou?',
                    prefixText: 'R\$ ',
                    prefixStyle: TextStyle(color: AppColors.success, fontSize: 22, fontWeight: FontWeight.w600),
                    hintText: '0,00',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                ),
                if (amount > 0) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceLight,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        _SplitRow(
                          label: 'Caixa de segurança',
                          percent: state.config.safetyPercent,
                          value: safety,
                          color: AppColors.success,
                          fmt: NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$'),
                        ),
                        const SizedBox(height: 8),
                        _SplitRow(
                          label: 'Manutenção Fiorino',
                          percent: state.config.maintenancePercent,
                          value: maintenance,
                          color: AppColors.accent,
                          fmt: NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$'),
                        ),
                        const Divider(height: 16),
                        _SplitRow(
                          label: 'Disponível para você',
                          percent: state.config.availablePercent,
                          value: available,
                          color: AppColors.primary,
                          fmt: NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$'),
                          bold: true,
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: notesCtrl,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: const InputDecoration(labelText: 'Observação (opcional)', hintText: 'ex: Dia cheio, choveu à tarde...'),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: amount <= 0 ? null : () {
                    ref.read(fiorinoProvider.notifier).addEntry(
                      amount,
                      notes: notesCtrl.text.isEmpty ? null : notesCtrl.text,
                      date: selectedDate,
                    );
                    Navigator.pop(ctx);
                  },
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    backgroundColor: AppColors.success,
                  ),
                  child: const Text('Registrar', style: TextStyle(fontSize: 16)),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _EntryHistoryTile extends ConsumerWidget {
  final FiorinoEntry entry;
  final NumberFormat fmt;

  const _EntryHistoryTile({required this.entry, required this.fmt});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Dismissible(
      key: Key(entry.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        child: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
      ),
      confirmDismiss: (_) => showDialog<bool>(
        context: context,
        builder: (dlg) => AlertDialog(
          title: const Text('Apagar entrada?'),
          content: Text('${DateFormat('dd/MM').format(entry.date)} — ${fmt.format(entry.amount)}', style: AppText.body()),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dlg, false), child: const Text('Cancelar')),
            TextButton(onPressed: () => Navigator.pop(dlg, true), child: const Text('Apagar', style: TextStyle(color: AppColors.danger))),
          ],
        ),
      ),
      onDismissed: (_) => ref.read(fiorinoProvider.notifier).deleteEntry(entry.id),
      child: ListRow(
        leading: DateTile(date: entry.date),
        title: dayGroupLabel(entry.date, DateTime.now()),
        detail: entry.notes ?? 'livre ${fmt.format(entry.available)} · comb. ${fmt.format(entry.toFuel)}',
        trailing: Text(fmt.format(entry.amount), style: AppText.figure(size: 14)),
      ),
    );
  }
}

class _SplitRow extends StatelessWidget {
  final String label;
  final double percent;
  final double value;
  final Color color;
  final NumberFormat fmt;
  final bool bold;

  const _SplitRow({required this.label, required this.percent, required this.value, required this.color, required this.fmt, this.bold = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: bold ? AppColors.textPrimary : AppColors.textSecondary, fontSize: 13, fontWeight: bold ? FontWeight.w600 : FontWeight.w400),
          ),
        ),
        Text(
          '${(percent * 100).toStringAsFixed(0)}%',
          style: TextStyle(color: AppColors.textMuted, fontSize: 12),
        ),
        const SizedBox(width: 10),
        Text(
          fmt.format(value),
          style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class _PercentSlider extends StatelessWidget {
  final String label;
  final Color color;
  final IconData icon;
  final double value;
  final ValueChanged<double> onChanged;

  const _PercentSlider({required this.label, required this.color, required this.icon, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: color, size: 16),
            const SizedBox(width: 6),
            Expanded(child: Text(label, style: const TextStyle(color: AppColors.textPrimary, fontSize: 13, fontWeight: FontWeight.w500))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: color.withOpacity(0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text('${(value * 100).round()}%', style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
        SliderTheme(
          data: SliderThemeData(
            activeTrackColor: color,
            inactiveTrackColor: color.withOpacity(0.2),
            thumbColor: color,
            overlayColor: color.withOpacity(0.1),
            trackHeight: 4,
          ),
          child: Slider(
            value: value,
            min: 0.0,
            max: 0.5,
            divisions: 50,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

// Pot colors (categorical, always labelled).
const _cSafety = AppColors.success;
const _cMaint = AppColors.accent;
const _cFuel = AppColors.committed;
const _cFree = AppColors.primary;

class _Pot {
  final String label;
  final IconData icon;
  final Color color;
  final double percent;
  final double period;
  final double total;
  const _Pot(this.label, this.icon, this.color, this.percent, this.period, this.total);

  String get short => switch (label) {
        'Caixa de segurança' => 'Segurança',
        _ => label,
      };
}
