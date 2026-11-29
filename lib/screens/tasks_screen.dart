import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../theme/app_theme.dart';
import '../widgets/ui.dart';
import '../providers/task_provider.dart';
import '../providers/shopping_provider.dart';
import '../models/task.dart';
import '../models/shopping_item.dart';
import '../logic/money.dart';
import '../models/week_item.dart';
import '../providers/week_provider.dart';
import 'week_planner.dart';

class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> with SingleTickerProviderStateMixin {
  late TabController _tab;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 3, vsync: this);
    _tab.addListener(() => setState(() {}));
    // The week widget asks to add something on a given day.
    WidgetsBinding.instance.addPostFrameCallback((_) => _consumeAddRequest(ref.read(weekAddRequestProvider)));
  }

  void _consumeAddRequest(DateTime? day) {
    if (day == null || !mounted) return;
    ref.read(weekAddRequestProvider.notifier).state = null;
    _tab.animateTo(0);
    showWeekItemSheet(context, ref, date: day);
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<DateTime?>(weekAddRequestProvider, (_, day) => _consumeAddRequest(day));
    final taskState = ref.watch(taskProvider);
    final shopState = ref.watch(shoppingProvider);
    final weekState = ref.watch(weekProvider);
    final isWeekTab = _tab.index == 0;
    final isTasksTab = _tab.index == 1;
    final weekOpen = weekState.week(weekStart(DateTime.now())).where((i) => !i.done).length;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            ScreenHeader(
              title: isWeekTab ? 'Semana' : (isTasksTab ? 'Tarefas' : 'Compras'),
              subtitle: isWeekTab
                  ? 'Compromissos, tarefas e compras de cada dia'
                  : isTasksTab
                      ? '${taskState.pendingTasks.length} pendente${taskState.pendingTasks.length == 1 ? '' : 's'} · ordem da IA'
                      : '${shopState.pendingItems.length} ite${shopState.pendingItems.length == 1 ? 'm' : 'ns'} na lista',
              action: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isTasksTab && taskState.pendingTasks.isNotEmpty)
                    _AIButton(
                      isAnalyzing: taskState.isAnalyzing,
                      onTap: () => ref.read(taskProvider.notifier).analyzeWithAI(),
                    )
                  else if (!isTasksTab && shopState.pendingItems.isNotEmpty)
                    _AIButton(
                      isAnalyzing: shopState.isAnalyzing,
                      onTap: () => ref.read(shoppingProvider.notifier).analyzeWithAI(),
                    ),
                  const SizedBox(width: AppSpace.sm),
                  PillButton(
                    label: isWeekTab ? 'Anotar' : 'Novo',
                    icon: Icons.add_rounded,
                    onTap: () => isWeekTab
                        ? showWeekItemSheet(context, ref)
                        : (isTasksTab ? _showAddTask(context) : _showAddItem(context)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.lg),
            SegmentedTabs(controller: _tab, labels: [
              'Semana${weekOpen > 0 ? ' · $weekOpen' : ''}',
              'Tarefas${taskState.pendingTasks.isNotEmpty ? ' · ${taskState.pendingTasks.length}' : ''}',
              'Compras${shopState.pendingItems.isNotEmpty ? ' · ${shopState.pendingItems.length}' : ''}',
            ]),
            const SizedBox(height: AppSpace.sm),
            Expanded(
              child: TabBarView(
                controller: _tab,
                children: [
                  const WeekTab(),
                  _TasksTab(state: taskState, onAdd: () => _showAddTask(context)),
                  _ShoppingTab(state: shopState),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddTask(BuildContext context) {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    TaskCategory category = TaskCategory.personal;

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
              const SheetTitle('Nova tarefa'),
              TextField(
                controller: titleCtrl,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: const InputDecoration(labelText: 'O que precisa fazer?'),
                autofocus: true,
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descCtrl,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: const InputDecoration(labelText: 'Detalhes (opcional)'),
                maxLines: 2,
              ),
              const SizedBox(height: 12),
              const Text('Categoria', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: TaskCategory.values.map((c) {
                  final selected = category == c;
                  final label = switch (c) {
                    TaskCategory.financial => 'Financeiro',
                    TaskCategory.vehicle => 'Veículo',
                    TaskCategory.personal => 'Pessoal',
                    TaskCategory.work => 'Trabalho',
                    TaskCategory.health => 'Saúde',
                    TaskCategory.other => 'Outro',
                  };
                  return GestureDetector(
                    onTap: () => setState(() => category = c),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: selected ? AppColors.primary.withOpacity(0.2) : AppColors.surfaceLight,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: selected ? AppColors.primary : Colors.transparent),
                      ),
                      child: Text(label, style: TextStyle(color: selected ? AppColors.primary : AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w500)),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  if (titleCtrl.text.isEmpty) return;
                  ref.read(taskProvider.notifier).addTask(Task(
                    id: const Uuid().v4(),
                    title: titleCtrl.text,
                    description: descCtrl.text.isEmpty ? null : descCtrl.text,
                    category: category,
                    createdAt: DateTime.now(),
                  ));
                  Navigator.pop(ctx);
                },
                style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                child: const Text('Adicionar'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAddItem(BuildContext context) {
    final descCtrl = TextEditingController();
    final qtyCtrl = TextEditingController(text: '1');
    final priceCtrl = TextEditingController();
    ShoppingCategory category = ShoppingCategory.alimentacao;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SheetTitle('Adicionar item'),
              TextField(
                controller: descCtrl,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: const InputDecoration(labelText: 'O que comprar?', hintText: 'ex: Leite, Shampoo, Fone...'),
                autofocus: true,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: priceCtrl,
                      style: const TextStyle(color: AppColors.textPrimary),
                      decoration: const InputDecoration(labelText: 'Preço estimado (R\$)', hintText: '0,00'),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: qtyCtrl,
                      style: const TextStyle(color: AppColors.textPrimary),
                      decoration: const InputDecoration(labelText: 'Qtd'),
                      keyboardType: TextInputType.number,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text('Categoria', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: ShoppingCategory.values.map((c) {
                  final selected = category == c;
                  final label = switch (c) {
                    ShoppingCategory.alimentacao => '🛒 Alimentação',
                    ShoppingCategory.limpeza => '🧹 Limpeza',
                    ShoppingCategory.higiene => '🧴 Higiene',
                    ShoppingCategory.eletronico => '📱 Eletrônico',
                    ShoppingCategory.roupa => '👕 Roupa',
                    ShoppingCategory.farmacia => '💊 Farmácia',
                    ShoppingCategory.outro => '📦 Outro',
                  };
                  return GestureDetector(
                    onTap: () => setState(() => category = c),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: selected ? AppColors.primary.withOpacity(0.2) : AppColors.surfaceLight,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: selected ? AppColors.primary : Colors.transparent),
                      ),
                      child: Text(label, style: TextStyle(color: selected ? AppColors.primary : AppColors.textSecondary, fontSize: 12)),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () {
                  if (descCtrl.text.isEmpty) return;
                  final qty = int.tryParse(qtyCtrl.text) ?? 1;
                  final price = parseMoney(priceCtrl.text);
                  ref.read(shoppingProvider.notifier).add(ShoppingItem(
                    id: const Uuid().v4(),
                    description: descCtrl.text,
                    quantity: qty.clamp(1, 999),
                    estimatedPrice: price,
                    category: category,
                    createdAt: DateTime.now(),
                  ));
                  Navigator.pop(ctx);
                },
                style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                child: const Text('Adicionar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AIButton extends StatelessWidget {
  final bool isAnalyzing;
  final VoidCallback onTap;
  const _AIButton({required this.isAnalyzing, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Pedir para a IA ordenar por prioridade',
      child: Material(
        color: AppColors.primary.withOpacity(0.12),
        shape: StadiumBorder(side: BorderSide(color: AppColors.primary.withOpacity(0.35))),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: isAnalyzing ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.all(9),
            child: isAnalyzing
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.auto_awesome_rounded, color: AppColors.primaryLight, size: 16),
          ),
        ),
      ),
    );
  }
}

class _TasksTab extends StatelessWidget {
  final TaskState state;
  final VoidCallback onAdd;
  const _TasksTab({required this.state, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    if (state.isLoading) return const Center(child: CircularProgressIndicator());
    if (state.pendingTasks.isEmpty && state.doneTasks.isEmpty) {
      return _EmptyState(label: 'Mente livre!', sublabel: 'Nenhuma tarefa pendente.', icon: Icons.check_circle_outline_rounded, onAdd: onAdd);
    }
    const order = [
      (TaskPriority.urgent, 'Urgente', AppColors.danger),
      (TaskPriority.high, 'Alta prioridade', AppColors.warning),
      (TaskPriority.medium, 'Média', AppColors.primaryLight),
      (TaskPriority.low, 'Baixa', AppColors.textMuted),
      (TaskPriority.none, 'Sem prioridade', AppColors.textMuted),
    ];

    Widget group(String label, List<Task> items, {Color? color}) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GroupLabel(label, trailing: '${items.length}', color: color),
            Panel(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
              child: Column(children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _TaskTile(task: items[i]),
                ],
              ]),
            ),
          ],
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, 32),
      children: [
        if (state.pendingTasks.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 24),
            child: EmptyState(icon: Icons.check_circle_outline_rounded, title: 'Mente livre!', hint: 'Tudo concluído por aqui.'),
          ),
        for (final (prio, label, color) in order)
          if (state.pendingTasks.any((t) => t.effectivePriority == prio))
            group(label, state.pendingTasks.where((t) => t.effectivePriority == prio).toList(),
                color: prio == TaskPriority.urgent || prio == TaskPriority.high ? color : null),
        if (state.doneTasks.isNotEmpty) group('Concluídas', state.doneTasks, color: AppColors.success),
      ],
    );
  }
}

class _ShoppingTab extends ConsumerWidget {
  final ShoppingState state;
  const _ShoppingTab({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (state.isLoading) return const Center(child: CircularProgressIndicator(color: AppColors.primary));

    final fmt = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

    if (state.pendingItems.isEmpty && state.purchasedItems.isEmpty) {
      return _EmptyState(
        label: 'Lista vazia!',
        sublabel: 'Adicione itens para comprar.',
        icon: Icons.shopping_cart_outlined,
        onAdd: null,
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.sm, AppSpace.gutter, 32),
      children: [
        if (state.pendingItems.isNotEmpty)
          StatRow(stats: [
            StatTile(label: 'Itens', value: '${state.pendingItems.length}'),
            StatTile(
              label: 'Estimado',
              value: state.totalEstimated > 0 ? '~${fmt.format(state.totalEstimated)}' : '—',
              caption: state.totalEstimated > 0 ? null : 'informe preços',
            ),
          ]),
        if (state.pendingItems.any((i) => i.aiPriority != null))
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.md),
            child: Row(
              children: [
                const Icon(Icons.auto_awesome_rounded, color: AppColors.primaryLight, size: 14),
                const SizedBox(width: 6),
                Text('A IA ordenou por prioridade real de compra.', style: AppText.body(size: 12, color: AppColors.primaryLight)),
              ],
            ),
          ),
        if (state.pendingItems.isNotEmpty) ...[
          const GroupLabel('Para comprar'),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Column(children: [
              for (var i = 0; i < state.pendingItems.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                _ShoppingTile(item: state.pendingItems[i]),
              ],
            ]),
          ),
        ],
        if (state.purchasedItems.isNotEmpty) ...[
          Row(
            children: [
              const Expanded(child: GroupLabel('Comprados', color: AppColors.success)),
              TextButton(
                onPressed: () => ref.read(shoppingProvider.notifier).clearPurchased(),
                child: const Text('Limpar', style: TextStyle(color: AppColors.danger)),
              ),
            ],
          ),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Column(children: [
              for (var i = 0; i < state.purchasedItems.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                _ShoppingTile(item: state.purchasedItems[i]),
              ],
            ]),
          ),
        ],
      ],
    );
  }
}

class _ShoppingTile extends ConsumerWidget {
  final ShoppingItem item;
  const _ShoppingTile({required this.item});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
    final priorityColor = switch (item.effectivePriority) {
      ShoppingPriority.urgent => AppColors.danger,
      ShoppingPriority.high   => AppColors.warning,
      ShoppingPriority.medium => AppColors.primary,
      ShoppingPriority.low    => AppColors.textMuted,
      ShoppingPriority.none   => AppColors.surfaceBorder,
    };
    final priorityLabel = switch (item.effectivePriority) {
      ShoppingPriority.urgent => 'Urgente',
      ShoppingPriority.high   => 'Alta',
      ShoppingPriority.medium => 'Média',
      ShoppingPriority.low    => 'Baixa',
      ShoppingPriority.none   => null,
    };
    final catIcon = switch (item.category) {
      ShoppingCategory.alimentacao => Icons.restaurant_outlined,
      ShoppingCategory.limpeza     => Icons.cleaning_services_outlined,
      ShoppingCategory.higiene     => Icons.sanitizer_outlined,
      ShoppingCategory.eletronico  => Icons.devices_outlined,
      ShoppingCategory.roupa       => Icons.checkroom_outlined,
      ShoppingCategory.farmacia    => Icons.local_pharmacy_outlined,
      ShoppingCategory.outro       => Icons.shopping_bag_outlined,
    };

    final tone = switch (item.effectivePriority) {
      ShoppingPriority.urgent => Tone.bad,
      ShoppingPriority.high => Tone.warn,
      ShoppingPriority.medium => Tone.accent,
      _ => Tone.neutral,
    };
    return Dismissible(
      key: Key(item.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        child: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
      ),
      onDismissed: (_) => ref.read(shoppingProvider.notifier).delete(item.id),
      child: ListRow(
        onTap: () => ref.read(shoppingProvider.notifier).togglePurchased(item),
        muted: item.isPurchased,
        leading: _CheckCircle(done: item.isPurchased, color: priorityColor),
        title: item.quantity > 1 ? '${item.description} ×${item.quantity}' : item.description,
        detail: item.aiReason ?? _catLabel(item.category),
        detailColor: item.aiReason != null ? AppColors.primaryLight : null,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (priorityLabel != null && !item.isPurchased) ...[
              StatusChip(label: priorityLabel, tone: tone),
              const SizedBox(width: AppSpace.sm),
            ],
            if (item.estimatedPrice != null && !item.isPurchased)
              Text(fmt.format(item.estimatedPrice! * item.quantity), style: AppText.figure(size: 13, color: AppColors.textSecondary))
            else
              Icon(catIcon, size: 16, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }

  static String _catLabel(ShoppingCategory c) => switch (c) {
        ShoppingCategory.alimentacao => 'Alimentação',
        ShoppingCategory.limpeza => 'Limpeza',
        ShoppingCategory.higiene => 'Higiene',
        ShoppingCategory.eletronico => 'Eletrônico',
        ShoppingCategory.roupa => 'Roupa',
        ShoppingCategory.farmacia => 'Farmácia',
        ShoppingCategory.outro => 'Outro',
      };
}

/// Round check used by tasks and shopping rows.
class _CheckCircle extends StatelessWidget {
  final bool done;
  final Color color;
  const _CheckCircle({required this.done, required this.color});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done ? AppColors.success : Colors.transparent,
        border: Border.all(color: done ? AppColors.success : color, width: 2),
      ),
      child: done ? const Icon(Icons.check_rounded, size: 16, color: Color(0xFF0D1114)) : null,
    );
  }
}

class _TaskTile extends ConsumerWidget {
  final Task task;
  const _TaskTile({required this.task});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final priorityColor = switch (task.effectivePriority) {
      TaskPriority.urgent => AppColors.danger,
      TaskPriority.high   => AppColors.warning,
      TaskPriority.medium => AppColors.primary,
      TaskPriority.low    => AppColors.textMuted,
      TaskPriority.none   => AppColors.surfaceBorder,
    };
    final priorityLabel = switch (task.effectivePriority) {
      TaskPriority.urgent => 'Urgente',
      TaskPriority.high   => 'Alta',
      TaskPriority.medium => 'Média',
      TaskPriority.low    => 'Baixa',
      TaskPriority.none   => null,
    };
    final categoryIcon = switch (task.category) {
      TaskCategory.financial => Icons.account_balance_wallet_outlined,
      TaskCategory.vehicle   => Icons.directions_car_outlined,
      TaskCategory.work      => Icons.work_outline_rounded,
      TaskCategory.health    => Icons.favorite_outline_rounded,
      TaskCategory.personal  => Icons.person_outline_rounded,
      TaskCategory.other     => Icons.more_horiz_rounded,
    };

    final tone = switch (task.effectivePriority) {
      TaskPriority.urgent => Tone.bad,
      TaskPriority.high => Tone.warn,
      TaskPriority.medium => Tone.accent,
      _ => Tone.neutral,
    };
    final now = DateTime.now();
    String? due;
    Color? dueColor;
    if (task.dueDate != null && !task.isDone) {
      final d = DateTime(task.dueDate!.year, task.dueDate!.month, task.dueDate!.day);
      final days = d.difference(DateTime(now.year, now.month, now.day)).inDays;
      due = days < 0 ? 'Atrasada ${-days}d' : days == 0 ? 'Hoje' : days == 1 ? 'Amanhã' : 'até ${DateFormat('dd/MM').format(d)}';
      dueColor = days <= 1 ? AppColors.danger : days <= 7 ? AppColors.warning : null;
    }
    final detail = [
      if (due != null) due,
      task.aiReason ?? task.description ?? '',
    ].where((e) => e.isNotEmpty).join(' · ');

    return Dismissible(
      key: Key(task.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        child: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
      ),
      onDismissed: (_) => ref.read(taskProvider.notifier).deleteTask(task.id),
      child: ListRow(
        onTap: () => ref.read(taskProvider.notifier).toggleDone(task),
        muted: task.isDone,
        leading: _CheckCircle(done: task.isDone, color: priorityColor),
        title: task.title,
        detail: detail.isEmpty ? null : detail,
        detailColor: dueColor ?? (task.aiReason != null ? AppColors.primaryLight : null),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (priorityLabel != null && !task.isDone) ...[
              StatusChip(label: priorityLabel, tone: tone),
              const SizedBox(width: AppSpace.sm),
            ],
            Icon(categoryIcon, size: 16, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final String label;
  final String sublabel;
  final IconData icon;
  final VoidCallback? onAdd;
  const _EmptyState({required this.label, required this.sublabel, required this.icon, this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        EmptyState(icon: icon, title: label, hint: sublabel),
        if (onAdd != null) PillButton(label: 'Adicionar', icon: Icons.add_rounded, onTap: onAdd),
      ],
    );
  }
}
