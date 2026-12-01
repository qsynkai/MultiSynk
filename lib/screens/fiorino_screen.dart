import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../theme/app_theme.dart';
import '../widgets/ui.dart';
import '../widgets/period_widgets.dart';
import '../providers/fiorino_provider.dart';
import '../models/fiorino_entry.dart';
import '../logic/money.dart';
import '../logic/fiorino_fuel.dart';
import '../widgets/savings_nudge.dart';
import '../models/fixed_expense.dart';
import '../providers/fixed_expense_provider.dart';
import 'finance_screen.dart' show showFixedExpenseSheet;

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
    final fuel           = fuelSummary(displayEntries, state.config);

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

            // A receber (a prazo)
            if (state.openPending.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.md, AppSpace.gutter, 0),
                  child: _PendingPanel(state: state, fmt: fmt),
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
                      if (state.pendingIn(displayEntries) > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            'entrou no dia ${fmt.format(state.receivedIn(displayEntries))} · a prazo ${fmt.format(state.pendingIn(displayEntries))}',
                            style: AppText.body(size: 12, color: AppColors.textMuted),
                          ),
                        ),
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

            // Combustível × km
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.md, AppSpace.gutter, 0),
                child: _FuelPanel(
                  summary: fuel,
                  config: state.config,
                  isWeek: isSemana,
                  fmt: fmt,
                  onConfig: () => _showConfigSheet(context, state.config),
                ),
              ),
            ),

            // Gastos fixos da Fiorino
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.md, AppSpace.gutter, 0),
                child: _FiorinoFixedPanel(fmt: fmt, monthFree: state.monthAvailableReceived),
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
                            _EntryHistoryTile(entry: displayEntries[i], fmt: fmt, state: state),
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
    final kmlCtrl = TextEditingController(text: _num1(config.kmPerLiter));
    final priceCtrl = TextEditingController(text: config.fuelPrice.toStringAsFixed(2).replaceAll('.', ','));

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
                const Text('Defina quanto de cada entrada vai para cada cofrinho e os dados de combustível.', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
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
                const SizedBox(height: 18),
                Text('COMBUSTÍVEL', style: AppText.label()),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: kmlCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Consumo', suffixText: 'km/L'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: priceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Preço do litro', prefixText: 'R\$ '),
                      ),
                    ),
                  ],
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
                          final kml = parseMoney(kmlCtrl.text);
                          final price = parseMoney(priceCtrl.text);
                          ref.read(fiorinoProvider.notifier).updateConfig(
                            config.copyWith(
                              safetyPercent: safety,
                              maintenancePercent: maintenance,
                              fuelPercent: fuel,
                              kmPerLiter: kml != null && kml > 0 ? kml : null,
                              fuelPrice: price != null && price > 0 ? price : null,
                            ),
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
            if (today.hasPending)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  today.receivedAt != null
                      ? 'Entrou ${fmt.format(today.receivedOnDay)} no dia · ${fmt.format(today.pendingAmount)} ${today.pendingSource ?? 'a prazo'} já sacado'
                      : 'Entrou ${fmt.format(today.receivedOnDay)} no dia · ${fmt.format(today.pendingAmount)} ${today.pendingSource ?? 'a prazo'} '
                          'para sacar ${DateFormat('EEE dd/MM', 'pt_BR').format(today.availableOn ?? today.date)}',
                  style: AppText.body(size: 12.5, color: today.receivedAt != null ? AppColors.success : AppColors.warning),
                ),
              ),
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
            const SizedBox(height: AppSpace.md),
            _TodayFuel(entry: today, config: state.config, fmt: fmt,
                onEdit: () => showFiorinoEntrySheet(context, ref, state, existing: today)),
            const SizedBox(height: AppSpace.xs),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: () => showFiorinoEntrySheet(context, ref, state, existing: today),
                  icon: const Icon(Icons.edit_rounded, size: 16, color: AppColors.textMuted),
                  label: Text('Editar', style: AppText.body(size: 12.5, color: AppColors.textMuted)),
                ),
                TextButton.icon(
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
              ],
            ),
          ] else ...[
            Text('Quanto entrou hoje?', style: AppText.title(size: 20)),
            const SizedBox(height: 4),
            Text('Informe o valor e os km rodados: o app divide nos cofrinhos e calcula o combustível do dia.', style: AppText.body(size: 12.5, color: AppColors.textMuted)),
            const SizedBox(height: AppSpace.md),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => showFiorinoEntrySheet(context, ref, state),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Registrar entrada'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _EntryHistoryTile extends ConsumerWidget {
  final FiorinoEntry entry;
  final NumberFormat fmt;

  final FiorinoState state;

  const _EntryHistoryTile({required this.entry, required this.fmt, required this.state});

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
        onTap: () => showFiorinoEntrySheet(context, ref, state, existing: entry),
        detail: _historyDetail(entry, state.config, fmt),
        detailColor: entry.km == null ? AppColors.warning : null,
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

// ── Combustível × km ─────────────────────────────────────────────────────────

String _num1(double v) => NumberFormat('#,##0.#', 'pt_BR').format(v);
String _kmText(double km) => '${NumberFormat('#,##0.#', 'pt_BR').format(km)} km';

String _historyDetail(FiorinoEntry e, FiorinoConfig c, NumberFormat fmt) {
  final day = fuelDay(e, c);
  final parts = <String>[
    if (day != null) '${_kmText(day.km)} · comb. ${fmt.format(day.cost)}' else 'sem km · toque para informar',
    if (e.fuelSpent != null && e.fuelSpent! > 0) 'abasteceu ${fmt.format(e.fuelSpent)}',
    if (e.isPendingOpen) '${fmt.format(e.pendingAmount)} a receber',
    if (e.notes != null && e.notes!.isNotEmpty) e.notes!,
  ];
  return parts.join(' · ');
}

/// Stat tiles side by side, without the outer panel (for use inside a Panel).
class _InlineStats extends StatelessWidget {
  final List<StatTile> stats;
  const _InlineStats(this.stats);

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        children: [
          for (var i = 0; i < stats.length; i++) ...[
            if (i > 0) const VerticalDivider(width: 20, thickness: 1, color: AppColors.surfaceBorder),
            Expanded(child: stats[i]),
          ],
        ],
      ),
    );
  }
}

/// Combustível do dia dentro do cartão "Hoje".
class _TodayFuel extends StatelessWidget {
  final FiorinoEntry entry;
  final FiorinoConfig config;
  final NumberFormat fmt;
  final VoidCallback onEdit;

  const _TodayFuel({required this.entry, required this.config, required this.fmt, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final day = fuelDay(entry, config);
    if (day == null) {
      return Material(
        color: AppColors.warning.withOpacity(0.08),
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.control),
          onTap: onEdit,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Icon(Icons.speed_rounded, size: 18, color: AppColors.warning),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Quantos km rodou hoje? Informe para ver o gasto de combustível do dia.',
                      style: AppText.body(size: 12.5, color: AppColors.textSecondary)),
                ),
                const Icon(Icons.chevron_right_rounded, color: AppColors.warning),
              ],
            ),
          ),
        ),
      );
    }

    final balance = day.potBalance;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _InlineStats([
            StatTile(label: 'Rodou', value: _kmText(day.km), caption: '${fmt.format(day.earnedPerKm)}/km'),
            StatTile(
              label: 'Gasto',
              value: fmt.format(day.cost),
              color: _cFuel,
              caption: '${_num1(day.liters)} L · ${(day.shareOfEarnings * 100).round()}%',
            ),
            StatTile(
              label: 'Sobrou',
              value: fmt.format(day.netAfterFuel),
              color: day.netAfterFuel >= 0 ? AppColors.success : AppColors.danger,
              caption: 'líquido',
            ),
          ]),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(balance >= 0 ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                  size: 15, color: balance >= 0 ? AppColors.success : AppColors.warning),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  balance >= 0
                      ? 'Cofrinho do dia (${fmt.format(entry.toFuel)}) cobre o combustível · sobra ${fmt.format(balance)}'
                      : 'Cofrinho do dia (${fmt.format(entry.toFuel)}) não cobre · faltam ${fmt.format(-balance)}',
                  style: AppText.body(size: 11.5, color: AppColors.textMuted),
                ),
              ),
            ],
          ),
          if (entry.fuelSpent != null && entry.fuelSpent! > 0) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.local_gas_station_rounded, size: 15, color: _cFuel),
                const SizedBox(width: 6),
                Text('Abasteceu ${fmt.format(entry.fuelSpent)} hoje',
                    style: AppText.body(size: 11.5, color: AppColors.textMuted)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Resumo de km e combustível da semana / do mês.
class _FuelPanel extends StatelessWidget {
  final FuelSummary summary;
  final FiorinoConfig config;
  final bool isWeek;
  final NumberFormat fmt;
  final VoidCallback onConfig;

  const _FuelPanel({
    required this.summary,
    required this.config,
    required this.isWeek,
    required this.fmt,
    required this.onConfig,
  });

  @override
  Widget build(BuildContext context) {
    final s = summary;
    return Panel(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconTile(icon: Icons.local_gas_station_rounded, color: _cFuel, size: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(isWeek ? 'COMBUSTÍVEL NA SEMANA' : 'COMBUSTÍVEL NO MÊS', style: AppText.label()),
                    const SizedBox(height: 2),
                    Text('${_num1(config.kmPerLiter)} km/L · litro ${fmt.format(config.fuelPrice)}',
                        style: AppText.body(size: 11.5, color: AppColors.textMuted)),
                  ],
                ),
              ),
              TextButton(onPressed: onConfig, child: const Text('Ajustar')),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          if (!s.hasData)
            Text(
              s.entriesWithoutKm > 0
                  ? 'As entradas deste período estão sem km. Toque numa entrada abaixo e informe os km rodados para ver o gasto de combustível.'
                  : 'Registre a entrada do dia com os km rodados para acompanhar o combustível por dia e no mês.',
              style: AppText.body(size: 12.5, color: AppColors.textMuted),
            )
          else ...[
            _InlineStats([
              StatTile(label: 'Rodou', value: _kmText(s.km), caption: '${_num1(s.avgKmPerDay)}/dia'),
              StatTile(label: 'Gasto', value: fmt.format(s.cost), color: _cFuel, caption: '${fmt.format(s.avgCostPerDay)}/dia'),
              StatTile(label: 'Por km', value: fmt.format(s.costPerKm), caption: '${_num1(s.liters)} L'),
            ]),
            const SizedBox(height: AppSpace.sm),
            const Divider(height: 1),
            ListRow(
              leading: const IconTile(icon: Icons.savings_rounded, color: AppColors.success, size: 32),
              title: 'Sobrou após combustível',
              detail: '${fmt.format(s.earnedOnKmDays)} − ${fmt.format(s.cost)}',
              trailing: Text(fmt.format(s.netAfterFuel),
                  style: AppText.figure(size: 14, color: s.netAfterFuel >= 0 ? AppColors.success : AppColors.danger)),
            ),
            ListRow(
              leading: IconTile(
                icon: s.potBalance >= 0 ? Icons.check_rounded : Icons.warning_amber_rounded,
                color: s.potBalance >= 0 ? AppColors.success : AppColors.warning,
                size: 32,
              ),
              title: 'Cofrinho combustível',
              detail: s.potBalance >= 0
                  ? 'separou ${fmt.format(s.fuelPot)} · cobre'
                  : 'separou ${fmt.format(s.fuelPot)} · suba o %',
              detailColor: s.potBalance >= 0 ? null : AppColors.warning,
              trailing: Text('${s.potBalance >= 0 ? '+' : '−'}${fmt.format(s.potBalance.abs())}',
                  style: AppText.figure(size: 14, color: s.potBalance >= 0 ? AppColors.success : AppColors.warning)),
            ),
            if (s.realSpent > 0)
              ListRow(
                leading: const IconTile(icon: Icons.receipt_long_rounded, color: AppColors.accent, size: 32),
                title: 'Abastecido de verdade',
                detail: s.realKmPerLiter != null ? 'consumo real ≈ ${_num1(s.realKmPerLiter!)} km/L' : null,
                trailing: Text(fmt.format(s.realSpent), style: AppText.figure(size: 14)),
              ),
            if (s.mostExpensiveDay != null && s.days.length > 1)
              ListRow(
                leading: DateTile(date: s.mostExpensiveDay!.entry.date, width: 40),
                title: 'Dia que mais gastou',
                detail: _kmText(s.mostExpensiveDay!.km),
                trailing: Text(fmt.format(s.mostExpensiveDay!.cost), style: AppText.figure(size: 14, color: _cFuel)),
              ),
            if (s.entriesWithoutKm > 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded, size: 14, color: AppColors.warning),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${s.entriesWithoutKm} dia${s.entriesWithoutKm == 1 ? '' : 's'} sem km informado — fora da conta',
                        style: AppText.body(size: 11.5, color: AppColors.warning),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Sheet to register (or edit) a day's entry: amount, km and optional fill-up.
void showFiorinoEntrySheet(BuildContext context, WidgetRef ref, FiorinoState state, {FiorinoEntry? existing}) {
  String num(double? v) => v == null ? '' : _num1(v).replaceAll('.', '');
  String money(double? v) => v == null ? '' : v.toStringAsFixed(2).replaceAll('.', ',');
  final amountCtrl = TextEditingController(text: money(existing?.amount));
  final kmCtrl = TextEditingController(text: num(existing?.km));
  final fuelCtrl = TextEditingController(text: money(existing?.fuelSpent));
  final notesCtrl = TextEditingController(text: existing?.notes ?? '');
  DateTime selectedDate = existing?.date ?? DateTime.now();
  // Parte a prazo (ex.: Lalamove libera para saque na semana seguinte).
  bool hasPending = existing?.hasPending ?? false;
  final pendingCtrl = TextEditingController(text: existing != null && existing.hasPending ? money(existing.pendingAmount) : '');
  String pendingSource = existing?.pendingSource ?? 'Lalamove';
  DateTime? availableOn = existing?.availableOn;
  final fmt = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
  final config = state.config;
  bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final amount = parseMoney(amountCtrl.text) ?? 0;
        final km = parseMoney(kmCtrl.text);
        final fuelPercent = existing?.fuelPercent ?? config.fuelPercent;
        final safetyPercent = existing?.safetyPercent ?? config.safetyPercent;
        final maintPercent = existing?.maintenancePercent ?? config.maintenancePercent;
        final freePercent = (1.0 - safetyPercent - maintPercent - fuelPercent).clamp(0.0, 1.0);
        final fuelCost = km != null && km > 0 && config.kmPerLiter > 0 ? km / config.kmPerLiter * config.fuelPrice : null;
        final isToday = sameDay(selectedDate, DateTime.now());
        final dateLabel = isToday
            ? 'Hoje, ${DateFormat('dd/MM', 'pt_BR').format(selectedDate)}'
            : DateFormat('EEE, dd/MM', 'pt_BR').format(selectedDate);

        return Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(existing == null ? 'Entrada do dia — Fiorino' : 'Editar entrada',
                          style: AppText.title(size: 17)),
                    ),
                    Material(
                      color: isToday ? AppColors.surfaceLight : AppColors.success.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: selectedDate,
                            firstDate: DateTime(2024),
                            lastDate: DateTime.now(),
                          );
                          if (picked != null) setState(() => selectedDate = picked);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.calendar_today_rounded, size: 14,
                                  color: isToday ? AppColors.textMuted : AppColors.success),
                              const SizedBox(width: 6),
                              Text(dateLabel,
                                  style: AppText.body(size: 13, color: isToday ? AppColors.textSecondary : AppColors.success)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: amountCtrl,
                  style: AppText.money(26, weight: FontWeight.w700),
                  decoration: const InputDecoration(labelText: 'Quanto fez no dia (total)?', prefixText: 'R\$ ', hintText: '0,00'),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  autofocus: existing == null,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                SegmentedChoice<bool>(
                  selected: hasPending,
                  onChanged: (v) => setState(() {
                    hasPending = v;
                    if (v && availableOn == null) availableOn = nextPayoutDay(selectedDate);
                  }),
                  options: const [
                    (false, 'Recebi tudo', Icons.check_circle_rounded, AppColors.success),
                    (true, 'Parte a prazo', Icons.schedule_rounded, AppColors.warning),
                  ],
                ),
                if (hasPending) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: pendingCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Quanto ficou a prazo', prefixText: 'R\$ '),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Material(
                          color: AppColors.surfaceLight,
                          borderRadius: BorderRadius.circular(AppRadius.control),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(AppRadius.control),
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: availableOn ?? nextPayoutDay(selectedDate),
                                firstDate: DateTime(2024),
                                lastDate: DateTime.now().add(const Duration(days: 120)),
                              );
                              if (picked != null) setState(() => availableOn = picked);
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Libera para saque', style: AppText.body(size: 11, color: AppColors.textMuted)),
                                  const SizedBox(height: 2),
                                  Text(DateFormat('EEE, dd/MM', 'pt_BR').format(availableOn ?? nextPayoutDay(selectedDate)),
                                      style: AppText.body(size: 14, color: AppColors.textPrimary, weight: FontWeight.w600)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final src in const ['Lalamove', 'Outro app'])
                        ChoiceChip(
                          label: Text(src),
                          selected: pendingSource == src,
                          onSelected: (_) => setState(() => pendingSource = src),
                          showCheckmark: false,
                        ),
                      if (amount > 0)
                        ActionChip(
                          label: const Text('Tudo a prazo'),
                          onPressed: () => setState(() => pendingCtrl.text = money(amount)),
                        ),
                    ],
                  ),
                  Builder(builder: (_) {
                    final pending = (parseMoney(pendingCtrl.text) ?? 0).clamp(0.0, amount);
                    if (amount <= 0 || pending <= 0) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: [
                          const Icon(Icons.payments_rounded, size: 16, color: AppColors.success),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Entrou no dia ${fmt.format(amount - pending)} · a receber ${fmt.format(pending)} '
                              '($pendingSource, ${DateFormat('dd/MM', 'pt_BR').format(availableOn ?? nextPayoutDay(selectedDate))})',
                              style: AppText.body(size: 12.5, color: AppColors.textSecondary),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: kmCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Km rodados',
                          suffixText: 'km',
                          prefixIcon: Icon(Icons.speed_rounded, size: 20),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: fuelCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Abasteceu (opcional)',
                          prefixText: 'R\$ ',
                        ),
                      ),
                    ),
                  ],
                ),
                if (amount > 0 || fuelCost != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: AppColors.surfaceLight, borderRadius: BorderRadius.circular(12)),
                    child: Column(
                      children: [
                        if (amount > 0) ...[
                          _SplitRow(label: 'Caixa de segurança', percent: safetyPercent, value: amount * safetyPercent, color: _cSafety, fmt: fmt),
                          const SizedBox(height: 8),
                          _SplitRow(label: 'Manutenção Fiorino', percent: maintPercent, value: amount * maintPercent, color: _cMaint, fmt: fmt),
                          const SizedBox(height: 8),
                          _SplitRow(label: 'Cofrinho combustível', percent: fuelPercent, value: amount * fuelPercent, color: _cFuel, fmt: fmt),
                          const Divider(height: 16),
                          _SplitRow(label: 'Disponível para você', percent: freePercent, value: amount * freePercent, color: _cFree, fmt: fmt, bold: true),
                        ],
                        if (fuelCost != null) ...[
                          if (amount > 0) const SizedBox(height: 12),
                          Row(
                            children: [
                              const Icon(Icons.local_gas_station_rounded, size: 16, color: _cFuel),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Combustível do dia ≈ ${fmt.format(fuelCost)} (${_num1(km! / config.kmPerLiter)} L)'
                                  '${amount > 0 ? ' · sobra ${fmt.format(amount - fuelCost)}' : ''}',
                                  style: AppText.body(size: 12.5, color: AppColors.textSecondary),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(labelText: 'Observação (opcional)', hintText: 'ex: Dia cheio, choveu à tarde...'),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: amount <= 0
                      ? null
                      : () {
                          final fuelSpent = parseMoney(fuelCtrl.text);
                          final pending = hasPending ? (parseMoney(pendingCtrl.text) ?? 0).clamp(0.0, amount).toDouble() : 0.0;
                          final payout = pending > 0 ? (availableOn ?? nextPayoutDay(selectedDate)) : null;
                          final kmValue = km != null && km > 0 ? km : null;
                          final spentValue = fuelSpent != null && fuelSpent > 0 ? fuelSpent : null;
                          final notes = notesCtrl.text.trim().isEmpty ? null : notesCtrl.text.trim();
                          final notifier = ref.read(fiorinoProvider.notifier);
                          if (existing == null) {
                            showSavingsNudge(context, ref);
                            notifier.addEntry(amount,
                                notes: notes,
                                date: selectedDate,
                                km: kmValue,
                                fuelSpent: spentValue,
                                pendingAmount: pending,
                                pendingSource: pendingSource,
                                availableOn: payout);
                          } else {
                            notifier.updateEntry(existing.copyWith(
                              amount: amount,
                              date: selectedDate,
                              notes: notes,
                              clearNotes: notes == null,
                              km: kmValue,
                              clearKm: kmValue == null,
                              fuelSpent: spentValue,
                              clearFuelSpent: spentValue == null,
                              pendingAmount: pending,
                              pendingSource: pending > 0 ? pendingSource : null,
                              availableOn: payout,
                              clearReceivedAt: pending <= 0,
                            ));
                          }
                          Navigator.pop(ctx);
                        },
                  style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  child: Text(existing == null ? 'Registrar' : 'Salvar', style: const TextStyle(fontSize: 16)),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}


/// Próximo dia de saque: a segunda-feira da semana seguinte ao trabalho.
DateTime nextPayoutDay(DateTime workDay) {
  final d = DateTime(workDay.year, workDay.month, workDay.day);
  return d.add(Duration(days: 8 - d.weekday));
}


/// Valores a prazo (ex.: saldo Lalamove) ainda não sacados, agrupados pela data de saque.
class _PendingPanel extends ConsumerWidget {
  final FiorinoState state;
  final NumberFormat fmt;
  const _PendingPanel({required this.state, required this.fmt});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final groups = <String, List<FiorinoEntry>>{};
    for (final e in state.openPending) {
      final d = e.availableOn ?? e.date;
      groups.putIfAbsent('${e.pendingSource ?? 'A prazo'}|${DateTime(d.year, d.month, d.day).toIso8601String()}', () => []).add(e);
    }
    return Panel(
      borderColor: AppColors.warning.withOpacity(0.35),
      padding: const EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.lg, AppSpace.lg, AppSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconTile(icon: Icons.schedule_rounded, color: AppColors.warning, size: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('A RECEBER (A PRAZO)', style: AppText.label()),
                    Text('Só entra no "posso gastar" depois de sacar',
                        style: AppText.body(size: 11.5, color: AppColors.textMuted)),
                  ],
                ),
              ),
              Text(fmt.format(state.pendingTotal), style: AppText.figure(size: 16, color: AppColors.warning)),
            ],
          ),
          const SizedBox(height: 6),
          for (final entry in groups.entries) ...[
            const Divider(height: 1),
            Builder(builder: (_) {
              final list = entry.value;
              final source = entry.key.split('|').first;
              final when = list.first.availableOn ?? list.first.date;
              final whenDate = DateTime(when.year, when.month, when.day);
              final ready = !whenDate.isAfter(todayDate);
              final total = list.fold(0.0, (s, e) => s + e.pendingAmount);
              final days = whenDate.difference(todayDate).inDays;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    DateTile(date: when, tone: ready ? Tone.good : Tone.warn, width: 42),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(fmt.format(total), style: AppText.figure(size: 15)),
                          Text(
                            '$source · ${list.length} dia${list.length == 1 ? '' : 's'} · '
                            '${ready ? 'já pode sacar' : (days == 1 ? 'libera amanhã' : 'libera em $days dias')}',
                            style: AppText.body(size: 11.5, color: ready ? AppColors.success : AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.tonal(
                      onPressed: () => showDialog(
                        context: context,
                        builder: (d) => AlertDialog(
                          title: Text('Sacou ${fmt.format(total)}?'),
                          content: Text('Marca como recebido hoje. A parte livre entra no "posso gastar".', style: AppText.body()),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
                            TextButton(
                              onPressed: () {
                                Navigator.pop(d);
                                ref.read(fiorinoProvider.notifier).markWithdrawn([for (final e in list) e.id]);
                              },
                              child: const Text('Saquei'),
                            ),
                          ],
                        ),
                      ),
                      child: const Text('Saquei'),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}


/// Monthly fixed costs of the Fiorino (seguro, financiamento, rastreador, DAS...), like the
/// Studio's: paid check per month, and they come out of the Fiorino's free money before it
/// counts as household income.
class _FiorinoFixedPanel extends ConsumerWidget {
  final NumberFormat fmt;
  final double monthFree;
  const _FiorinoFixedPanel({required this.fmt, required this.monthFree});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fixedState = ref.watch(fixedExpenseProvider);
    final all = fixedState.expenses.where((e) => e.scope == 'fiorino').toList()
      ..sort((a, b) => a.dueDay.compareTo(b.dueDay));
    final now = DateTime.now();
    final paid = fixedState.paidIds(now.year, now.month);
    final total = fixedState.fiorinoTotal;
    final pending = fixedState.fiorinoExpenses.where((e) => !paid.contains(e.id)).fold(0.0, (s, e) => s + e.amount);
    final toHome = monthFree - total;
    final covered = monthFree >= total;

    return Panel(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconTile(icon: Icons.repeat_rounded, color: AppColors.spent, size: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('GASTOS FIXOS DA FIORINO', style: AppText.label()),
                    Text(all.isEmpty ? 'Seguro, financiamento, rastreador, DAS…' : '${fmt.format(total)} por mês · pendente ${fmt.format(pending)}',
                        style: AppText.body(size: 11.5, color: AppColors.textMuted)),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => showFixedExpenseSheet(context, ref, initialScope: 'fiorino'),
                child: const Text('+ Nova'),
              ),
            ],
          ),
          if (all.isNotEmpty) ...[
            const SizedBox(height: 6),
            for (final e in all) _FiorinoFixedRow(expense: e, paid: paid.contains(e.id), fmt: fmt),
            const Divider(height: 18),
            Row(children: [
              Icon(covered ? Icons.check_circle_rounded : Icons.warning_amber_rounded, size: 16,
                  color: covered ? AppColors.success : AppColors.warning),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Livre do mês ${fmt.format(monthFree)} − fixas ${fmt.format(total)} = '
                  '${covered ? 'vai para casa ${fmt.format(toHome)}' : 'faltam ${fmt.format(-toHome)}'}',
                  style: AppText.body(size: 12, color: covered ? AppColors.textSecondary : AppColors.warning),
                ),
              ),
            ]),
          ],
        ],
      ),
    );
  }
}

class _FiorinoFixedRow extends ConsumerWidget {
  final FixedExpense expense;
  final bool paid;
  final NumberFormat fmt;
  const _FiorinoFixedRow({required this.expense, required this.paid, required this.fmt});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final n = ref.read(fixedExpenseProvider.notifier);
    final active = expense.isActive;
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.control),
      onTap: () => showFixedExpenseSheet(context, ref, existing: expense),
      onLongPress: () async {
        final ok = await showDialog<bool>(
          context: context,
          builder: (d) => AlertDialog(
            title: const Text('Apagar gasto fixo?'),
            content: Text('"${expense.description}" sai dos gastos fixos da Fiorino.', style: AppText.body()),
            actions: [
              TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
              TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Apagar', style: TextStyle(color: AppColors.danger))),
            ],
          ),
        );
        if (ok == true) n.delete(expense.id);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            GestureDetector(
              onTap: !active ? null : () => paid ? n.unmarkPaid(expense.id, now.year, now.month) : n.markPaid(expense.id, now.year, now.month),
              child: Container(
                width: 24,
                height: 24,
                margin: const EdgeInsets.only(right: 12),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: paid ? AppColors.success.withOpacity(0.2) : Colors.transparent,
                  border: Border.all(color: paid ? AppColors.success : AppColors.textMuted, width: 1.5),
                ),
                child: paid ? const Icon(Icons.check_rounded, size: 15, color: AppColors.success) : null,
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(expense.description,
                      style: AppText.body(size: 13.5, color: active ? AppColors.textPrimary : AppColors.textMuted, weight: FontWeight.w600)
                          .copyWith(decoration: active ? null : TextDecoration.lineThrough)),
                  Text(
                    [
                      'vence dia ${expense.dueDay}',
                      if (paid) 'pago este mês' else if (now.day > expense.dueDay) 'atrasado',
                      if (!active) 'pausado',
                    ].join(' · '),
                    style: AppText.body(size: 11.5, color: !paid && active && now.day > expense.dueDay ? AppColors.danger : AppColors.textMuted),
                  ),
                ],
              ),
            ),
            Text(fmt.format(expense.amount), style: AppText.figure(size: 14, color: paid ? AppColors.textMuted : AppColors.textPrimary)),
          ],
        ),
      ),
    );
  }
}
