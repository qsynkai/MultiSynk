import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../theme/app_theme.dart';
import '../widgets/ui.dart';
import '../providers/vehicle_provider.dart';
import '../providers/fiorino_provider.dart';
import '../models/vehicle.dart';
import '../logic/money.dart';
import 'fiorino_screen.dart';

class VehiclesScreen extends ConsumerWidget {
  const VehiclesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vehicles = ref.watch(vehicleProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: ScreenHeader(
                title: 'Garagem',
                subtitle: vehicles.isEmpty
                    ? 'Carros, manutenções e gastos'
                    : '${vehicles.length} veículos · ${vehicles.fold(0, (s, v) => s + v.pendingItems.length)} manutenções pendentes',
              ),
            ),
            if (vehicles.isEmpty)
              SliverFillRemaining(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        ref.read(vehicleProvider.notifier).loadError != null
                            ? 'Erro ao carregar: ${ref.read(vehicleProvider.notifier).loadError}'
                            : 'Carregando veículos...',
                        style: const TextStyle(color: AppColors.textSecondary),
                        textAlign: TextAlign.center,
                      ),
                      if (ref.read(vehicleProvider.notifier).loadError != null) ...[
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: () => ref.read(vehicleProvider.notifier).load(),
                          child: const Text('Tentar novamente'),
                        ),
                      ],
                    ],
                  ),
                ),
              )
            else
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, i) => Padding(
                    padding: EdgeInsets.fromLTRB(AppSpace.gutter, i == 0 ? AppSpace.lg : AppSpace.md, AppSpace.gutter, 0),
                    child: _VehicleCard(vehicle: vehicles[i]),
                  ),
                  childCount: vehicles.length,
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      ),
    );
  }
}

class _VehicleCard extends ConsumerWidget {
  final Vehicle vehicle;
  const _VehicleCard({required this.vehicle});

  bool get _isMeriva => vehicle.id == 'meriva-001';

  Color get _accentColor => _isMeriva ? AppColors.primaryLight : AppColors.accent;
  Color get _vehicleDotColor => _isMeriva ? AppColors.merivaColor : AppColors.fiorioColor;
  String get _carImageAsset => _isMeriva ? 'assets/images/meriva.webp' : 'assets/images/fiorino.png';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
    final urgent = vehicle.pendingItems.where((i) => i.priority == MaintenancePriority.urgent).length;
    final pending = vehicle.pendingItems.length;
    final details = [
      vehicle.color,
      if (vehicle.year != null) '${vehicle.year}',
      if (vehicle.plate != null && vehicle.plate!.isNotEmpty) vehicle.plate!,
    ].join(' · ');

    return Panel(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Identity: name, use, details — photo on the right
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      StatusChip(
                        label: _isMeriva ? 'Família' : 'Trabalho',
                        tone: _isMeriva ? Tone.accent : Tone.info,
                      ),
                      const SizedBox(height: 8),
                      Text(vehicle.name, style: AppText.title(size: 24)),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: _vehicleDotColor,
                              shape: BoxShape.circle,
                              border: Border.all(color: AppColors.textMuted),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(details,
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.body(size: 12.5, color: AppColors.textMuted)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Image.asset(_carImageAsset, height: 96, width: 140, fit: BoxFit.contain),
              ],
            ),
          ),
          // Numbers
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
            child: Row(
              children: [
                Expanded(
                  child: StatTile(
                    label: 'Gasto total',
                    value: fmt.format(vehicle.totalSpent),
                    caption: _isMeriva ? 'conta nos gastos da casa' : 'fora do orçamento da casa',
                  ),
                ),
                Expanded(
                  child: StatTile(
                    label: 'Pendências',
                    value: '$pending',
                    color: urgent > 0 ? AppColors.danger : pending > 0 ? AppColors.warning : AppColors.success,
                    caption: urgent > 0 ? '$urgent urgente${urgent > 1 ? 's' : ''}' : pending == 0 ? 'tudo em dia' : null,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          // Maintenance
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('MANUTENÇÕES', style: AppText.label(color: AppColors.textSecondary))),
                    PillButton(
                      label: 'Adicionar',
                      icon: Icons.add_rounded,
                      primary: false,
                      color: _accentColor,
                      onTap: () => _showAddMaintenance(context, ref),
                    ),
                  ],
                ),
                if (vehicle.pendingItems.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.md),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_outline_rounded, color: AppColors.success, size: 18),
                        const SizedBox(width: AppSpace.sm),
                        Text('Tudo em dia', style: AppText.body()),
                      ],
                    ),
                  )
                else
                  for (final item in vehicle.pendingItems.take(4))
                    _MaintenanceTile(item: item, accentColor: _accentColor, vehicleId: vehicle.id),
                const SizedBox(height: AppSpace.md),
                Row(
                  children: [
                    Expanded(
                      child: _ActionButton(
                        label: 'Registrar gasto',
                        icon: Icons.receipt_long_rounded,
                        color: _accentColor,
                        onTap: () => _showAddExpense(context, ref),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: _ActionButton(
                        label: 'Histórico',
                        icon: Icons.history_rounded,
                        color: AppColors.textSecondary,
                        onTap: () => _showHistory(context),
                      ),
                    ),
                  ],
                ),
                if (vehicle.id == 'fiorino-001') ...[
                  const SizedBox(height: AppSpace.sm),
                  _FiorinoQuickEntry(vehicleId: vehicle.id),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showAddMaintenance(BuildContext context, WidgetRef ref) {
    final titleCtrl = TextEditingController();
    MaintenancePriority priority = MaintenancePriority.medium;
    double? cost;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SheetTitle('Nova manutenção — ${vehicle.name}'),
              TextField(
                controller: titleCtrl,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: const InputDecoration(labelText: 'O que precisa fazer?', hintText: 'ex: Troca de óleo'),
                autofocus: true,
              ),
              const SizedBox(height: 12),
              const Text('Prioridade', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
              const SizedBox(height: 8),
              Row(
                children: MaintenancePriority.values.map((p) {
                  final selected = priority == p;
                  final color = switch (p) {
                    MaintenancePriority.urgent => AppColors.danger,
                    MaintenancePriority.high => AppColors.warning,
                    MaintenancePriority.medium => AppColors.primary,
                    MaintenancePriority.low => AppColors.textMuted,
                  };
                  final label = switch (p) {
                    MaintenancePriority.urgent => 'Urgente',
                    MaintenancePriority.high => 'Alta',
                    MaintenancePriority.medium => 'Média',
                    MaintenancePriority.low => 'Baixa',
                  };
                  return Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => priority = p),
                      child: Container(
                        margin: const EdgeInsets.only(right: 4),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: selected ? color.withOpacity(0.2) : AppColors.surfaceLight,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: selected ? color : Colors.transparent),
                        ),
                        child: Text(label,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: selected ? color : AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w500)),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  if (titleCtrl.text.isEmpty) return;
                  ref.read(vehicleProvider.notifier).addMaintenanceItem(
                    vehicle.id,
                    MaintenanceItem(
                      id: const Uuid().v4(),
                      vehicleId: vehicle.id,
                      title: titleCtrl.text,
                      priority: priority,
                    ),
                  );
                  Navigator.pop(ctx);
                },
                style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                child: const Text('Salvar'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAddExpense(BuildContext context, WidgetRef ref) {
    final descCtrl = TextEditingController();
    final amountCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SheetTitle('Gasto — ${vehicle.name}'),
            TextField(
              controller: descCtrl,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(labelText: 'Descrição', hintText: 'ex: Pneu dianteiro'),
              autofocus: true,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amountCtrl,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(labelText: 'Valor (R\$)', hintText: '0,00'),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                final amount = parseMoney(amountCtrl.text);
                if (descCtrl.text.trim().isEmpty || amount == null) return;
                ref.read(vehicleProvider.notifier).addExpense(
                  vehicle.id,
                  descCtrl.text.trim(),
                  amount,
                  DateTime.now(),
                );
                Navigator.pop(ctx);
              },
              style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              child: const Text('Registrar'),
            ),
          ],
        ),
      ),
    );
  }

  void _showHistory(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => const Center(child: Text('Histórico em breve', style: TextStyle(color: AppColors.textSecondary))),
    );
  }
}

class _MaintenanceTile extends ConsumerWidget {
  final MaintenanceItem item;
  final Color accentColor;
  final String vehicleId;

  const _MaintenanceTile({required this.item, required this.accentColor, required this.vehicleId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (Tone tone, String label) = switch (item.priority) {
      MaintenancePriority.urgent => (Tone.bad, 'Urgente'),
      MaintenancePriority.high => (Tone.warn, 'Alta'),
      MaintenancePriority.medium => (Tone.accent, 'Média'),
      MaintenancePriority.low => (Tone.neutral, 'Baixa'),
    };
    return ListRow(
      leading: IconTile(icon: Icons.build_outlined, color: toneColor(tone), size: 34),
      title: item.title,
      detail: item.estimatedCost != null
          ? 'Estimado ${NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$').format(item.estimatedCost)}'
          : item.description,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StatusChip(label: label, tone: tone),
          IconButton(
            tooltip: 'Marcar como feita',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.radio_button_unchecked_rounded, size: 20, color: AppColors.textMuted),
            onPressed: () => ref.read(vehicleProvider.notifier).toggleMaintenanceDone(item),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _ActionButton({required this.label, required this.icon, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceLight,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.control),
        side: const BorderSide(color: AppColors.surfaceBorder),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.control),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 16),
              const SizedBox(width: 6),
              Text(label, style: AppText.body(size: 12.5, color: AppColors.textPrimary, weight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }
}

class _FiorinoQuickEntry extends ConsumerWidget {
  final String vehicleId;
  const _FiorinoQuickEntry({required this.vehicleId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fiorino = ref.watch(fiorinoProvider);
    final hasToday = fiorino.todayEntry != null;
    final fmt = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

    return Material(
      color: AppColors.accent.withOpacity(0.08),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.control),
        side: BorderSide(color: AppColors.accent.withOpacity(hasToday ? 0.45 : 0.25)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.control),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FiorinoScreen())),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              IconTile(icon: hasToday ? Icons.check_circle_rounded : Icons.add_rounded, color: AppColors.accent, size: 34),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(hasToday ? 'Entrada de hoje registrada' : 'Registrar entrada do dia',
                        style: AppText.body(size: 13, color: AppColors.textPrimary, weight: FontWeight.w700)),
                    Text(hasToday ? fmt.format(fiorino.todayEntry!.amount) : 'Abre os cofrinhos do Fiorino',
                        style: AppText.body(size: 11.5, color: AppColors.textMuted)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}
