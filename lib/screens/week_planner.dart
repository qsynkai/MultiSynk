import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../models/week_item.dart';
import '../providers/week_provider.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ui.dart';

Color weekKindColor(WeekKind k) => switch (k) {
      WeekKind.compromisso => AppColors.accent,
      WeekKind.compra => AppColors.warning,
      WeekKind.tarefa => AppColors.primaryLight,
    };

IconData weekKindIcon(WeekKind k) => switch (k) {
      WeekKind.compromisso => Icons.event_rounded,
      WeekKind.compra => Icons.shopping_basket_rounded,
      WeekKind.tarefa => Icons.check_box_outlined,
    };

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Weekly board: Monday..Sunday, each day with what was noted for it. Any week can be
/// opened, so things can be scheduled weeks ahead.
class WeekTab extends ConsumerStatefulWidget {
  const WeekTab({super.key});

  @override
  ConsumerState<WeekTab> createState() => _WeekTabState();
}

class _WeekTabState extends ConsumerState<WeekTab> {
  late DateTime _monday;

  @override
  void initState() {
    super.initState();
    _monday = weekStart(DateTime.now());
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(weekProvider);
    final today = dayOnly(DateTime.now());
    final isThisWeek = _monday == weekStart(today);
    final end = _monday.add(const Duration(days: 6));
    final weekItems = state.week(_monday);
    final open = weekItems.where((i) => !i.done).length;
    final later = state.after(_monday);
    final fmt = DateFormat('dd/MM', 'pt_BR');

    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.sm, AppSpace.gutter, 32),
      children: [
        const _ReminderStatus(),
        const SizedBox(height: AppSpace.sm),
        Row(
          children: [
            IconButton(
              onPressed: () => setState(() => _monday = _monday.subtract(const Duration(days: 7))),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Column(
                children: [
                  Text(isThisWeek ? 'Esta semana' : 'Semana de ${fmt.format(_monday)}',
                      style: AppText.body(size: 14.5, color: AppColors.textPrimary, weight: FontWeight.w700)),
                  Text('${fmt.format(_monday)} – ${fmt.format(end)} · ${open == 0 ? 'nada pendente' : '$open pendente${open == 1 ? '' : 's'}'}',
                      style: AppText.body(size: 12, color: AppColors.textMuted)),
                ],
              ),
            ),
            IconButton(
              onPressed: () => setState(() => _monday = _monday.add(const Duration(days: 7))),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        if (!isThisWeek)
          Center(
            child: TextButton(
              onPressed: () => setState(() => _monday = weekStart(today)),
              child: const Text('Voltar para esta semana'),
            ),
          ),
        const SizedBox(height: AppSpace.sm),
        for (var i = 0; i < 7; i++) ...[
          _DayCard(day: _monday.add(Duration(days: i)), items: state.on(_monday.add(Duration(days: i))), today: today),
          const SizedBox(height: AppSpace.sm),
        ],
        if (state.weeklySeries.isNotEmpty) ...[
          const SizedBox(height: AppSpace.sm),
          GroupLabel('Fixos toda semana', trailing: '${state.weeklySeries.length}'),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Column(children: [
              for (var i = 0; i < state.weeklySeries.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                _ItemRow(item: state.weeklySeries[i], seriesRow: true),
              ],
            ]),
          ),
        ],
        if (later.isNotEmpty) ...[
          const SizedBox(height: AppSpace.sm),
          GroupLabel('Mais adiante', trailing: '${later.length} agendado${later.length == 1 ? '' : 's'}'),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Column(children: [
              for (var i = 0; i < later.length && i < 8; i++) ...[
                if (i > 0) const Divider(height: 1),
                _ItemRow(item: later[i], showDate: true),
              ],
            ]),
          ),
        ],
      ],
    );
  }
}

class _DayCard extends ConsumerWidget {
  final DateTime day;
  final DateTime today;
  final List<WeekItem> items;
  const _DayCard({required this.day, required this.items, required this.today});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isToday = day == today;
    final past = day.isBefore(today);
    final label = _cap(DateFormat('EEEE', 'pt_BR').format(day));
    return Panel(
      borderColor: isToday ? AppColors.primary.withOpacity(0.6) : null,
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isToday ? AppColors.primary.withOpacity(0.18) : AppColors.surfaceLight,
                  borderRadius: BorderRadius.circular(AppRadius.tile),
                ),
                child: Text('${day.day}', style: AppText.money(15, color: isToday ? AppColors.primaryLight : AppColors.textPrimary)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isToday ? '$label · hoje' : label,
                  style: AppText.body(size: 14, color: past ? AppColors.textMuted : AppColors.textPrimary, weight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: 'Anotar neste dia',
                onPressed: () => showWeekItemSheet(context, ref, date: day),
                icon: const Icon(Icons.add_rounded, color: AppColors.primaryLight),
              ),
            ],
          ),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 44, bottom: 6),
              child: Text('Nada anotado', style: AppText.body(size: 12, color: AppColors.textMuted)),
            )
          else
            for (final it in items) _ItemRow(item: it),
        ],
      ),
    );
  }
}

class _ItemRow extends ConsumerWidget {
  final WeekItem item;
  final bool showDate;
  final bool seriesRow; // row of the "Fixos toda semana" list (no done toggle)
  const _ItemRow({required this.item, this.showDate = false, this.seriesRow = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = weekKindColor(item.kind);
    final meta = [
      if (seriesRow) 'toda ${DateFormat('EEEE', 'pt_BR').format(item.date)}${item.until != null ? ' até ${DateFormat('dd/MM').format(item.until!)}' : ''}',
      if (!seriesRow && item.weekly) 'toda semana',
      if (showDate) _cap(DateFormat('EEE dd/MM', 'pt_BR').format(item.date).replaceAll('.', '')),
      item.kind.label,
      if (item.time != null) item.time!,
      if (item.createdBy != null) 'por ${_cap(item.createdBy!)}',
    ].join(' · ');
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.control),
      onTap: () => showWeekItemSheet(context, ref, item: item),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            if (seriesRow)
              const Padding(
                padding: EdgeInsets.only(left: 5, right: 15),
                child: Icon(Icons.repeat_rounded, size: 22, color: AppColors.textMuted),
              )
            else
            GestureDetector(
              onTap: () => ref.read(weekProvider.notifier).toggle(item),
              child: Container(
                width: 24,
                height: 24,
                margin: const EdgeInsets.only(left: 5, right: 15),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: item.done ? color.withOpacity(0.25) : Colors.transparent,
                  border: Border.all(color: item.done ? color : color.withOpacity(0.7), width: 1.6),
                ),
                child: item.done ? Icon(Icons.check_rounded, size: 15, color: color) : null,
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: AppText.body(size: 13.5, color: item.done ? AppColors.textMuted : AppColors.textPrimary, weight: FontWeight.w600)
                        .copyWith(decoration: item.done ? TextDecoration.lineThrough : null),
                  ),
                  Text(meta, style: AppText.body(size: 11.5, color: AppColors.textMuted)),
                ],
              ),
            ),
            if (item.weekly && !seriesRow) ...[
              const Icon(Icons.repeat_rounded, size: 15, color: AppColors.textMuted),
              const SizedBox(width: 4),
            ],
            Icon(weekKindIcon(item.kind), size: 17, color: item.done ? AppColors.textMuted : color),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}

/// Add (or edit) something for a day — any date, so it can be scheduled weeks ahead.
void showWeekItemSheet(BuildContext context, WidgetRef ref, {DateTime? date, WeekItem? item}) {
  final titleCtrl = TextEditingController(text: item?.title ?? '');
  final notesCtrl = TextEditingController(text: item?.notes ?? '');
  WeekKind kind = item?.kind ?? WeekKind.tarefa;
  DateTime day = item?.date ?? dayOnly(date ?? DateTime.now());
  String? time = item?.time;
  bool weekly = item?.weekly ?? false;
  final isNew = item == null;
  // Editing from the "Fixos" list edits the whole series (no single day in focus).
  final isOccurrence = item != null && item.weekly && item.seriesStart != null;

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final today = dayOnly(DateTime.now());
        Widget dayChip(String label, DateTime d) => ChoiceChip(
              label: Text(label),
              selected: day == d,
              onSelected: (_) => setState(() => day = d),
              showCheckmark: false,
            );
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SheetTitle(isNew ? 'Anotar na semana' : 'Editar', subtitle: 'Aparece para os dois e no widget da semana'),
                TextField(
                  controller: titleCtrl,
                  autofocus: isNew,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'O que é?', hintText: 'ex: Dentista, comprar leite, pagar boleto'),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                SegmentedChoice<WeekKind>(
                  selected: kind,
                  onChanged: (v) => setState(() => kind = v),
                  options: [for (final k in WeekKind.values) (k, k.short, weekKindIcon(k), weekKindColor(k))],
                ),
                const SizedBox(height: 14),
                Text('QUANDO', style: AppText.label()),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  dayChip('Hoje', today),
                  dayChip('Amanhã', today.add(const Duration(days: 1))),
                  ActionChip(
                    avatar: const Icon(Icons.calendar_month_rounded, size: 16),
                    label: Text(_cap(DateFormat("EEE, dd 'de' MMM", 'pt_BR').format(day).replaceAll('.', ''))),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: day,
                        firstDate: DateTime(2024),
                        lastDate: today.add(const Duration(days: 730)),
                      );
                      if (picked != null) setState(() => day = dayOnly(picked));
                    },
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.schedule_rounded, size: 16),
                    label: Text(time ?? 'Sem horário'),
                    onPressed: () async {
                      final parts = time?.split(':');
                      final picked = await showTimePicker(
                        context: ctx,
                        initialTime: parts == null ? const TimeOfDay(hour: 9, minute: 0) : TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
                      );
                      if (picked != null) {
                        setState(() => time = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}');
                      }
                    },
                  ),
                  if (time != null)
                    ActionChip(label: const Text('Tirar horário'), onPressed: () => setState(() => time = null)),
                ]),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: weekly,
                  onChanged: (v) => setState(() => weekly = v),
                  secondary: const Icon(Icons.repeat_rounded),
                  title: Text('Repetir toda semana', style: AppText.body(size: 13.5, color: AppColors.textPrimary)),
                  subtitle: Text(
                    weekly ? 'Toda ${DateFormat('EEEE', 'pt_BR').format(day)}, a partir de ${DateFormat('dd/MM').format(day)}' : 'Evento fixo semanal',
                    style: AppText.body(size: 11.5, color: AppColors.textMuted),
                  ),
                ),
                TextField(controller: notesCtrl, decoration: const InputDecoration(labelText: 'Detalhes (opcional)')),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: titleCtrl.text.trim().isEmpty
                      ? null
                      : () {
                          final notes = notesCtrl.text.trim().isEmpty ? null : notesCtrl.text.trim();
                          final n = ref.read(weekProvider.notifier);
                          if (isNew) {
                            n.add(title: titleCtrl.text.trim(), date: day, kind: kind, time: time, notes: notes, weekly: weekly);
                          } else {
                            final base = item.series;
                            // A weekly event keeps its start unless the day was changed here.
                            final start = item.weekly && weekly && day == item.date ? base.date : day;
                            n.save(base.copyWith(
                              title: titleCtrl.text.trim(),
                              date: start,
                              kind: kind,
                              time: time,
                              clearTime: time == null,
                              notes: notes,
                              weekly: weekly,
                              done: weekly ? false : (item.weekly ? item.done : null),
                              doneDates: weekly ? null : const {},
                            ));
                          }
                          Navigator.pop(ctx);
                        },
                  style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  child: Text(isNew ? 'Anotar' : 'Salvar'),
                ),
                if (!isNew && !item.weekly)
                  TextButton.icon(
                    onPressed: () {
                      ref.read(weekProvider.notifier).delete(item.id);
                      Navigator.pop(ctx);
                    },
                    icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger, size: 18),
                    label: const Text('Apagar', style: TextStyle(color: AppColors.danger)),
                  ),
                if (!isNew && item.weekly) ...[
                  if (isOccurrence)
                    TextButton.icon(
                      onPressed: () {
                        ref.read(weekProvider.notifier).removeDay(item);
                        Navigator.pop(ctx);
                      },
                      icon: const Icon(Icons.event_busy_rounded, size: 18),
                      label: Text('Tirar só de ${DateFormat('dd/MM').format(item.date)}'),
                    ),
                  TextButton.icon(
                    onPressed: () {
                      final n = ref.read(weekProvider.notifier);
                      isOccurrence ? n.stopFrom(item, item.date) : n.stopFrom(item, dayOnly(DateTime.now()));
                      Navigator.pop(ctx);
                    },
                    icon: const Icon(Icons.stop_circle_outlined, color: AppColors.warning, size: 18),
                    label: Text(isOccurrence ? 'Parar de repetir a partir de ${DateFormat('dd/MM').format(item.date)}' : 'Parar de repetir a partir de hoje',
                        style: const TextStyle(color: AppColors.warning)),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      ref.read(weekProvider.notifier).delete(item.id);
                      Navigator.pop(ctx);
                    },
                    icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger, size: 18),
                    label: const Text('Apagar a série inteira', style: TextStyle(color: AppColors.danger)),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );
}


/// Whether the phone will show reminders, with a way to turn them on and to test.
class _ReminderStatus extends StatefulWidget {
  const _ReminderStatus();

  @override
  State<_ReminderStatus> createState() => _ReminderStatusState();
}

class _ReminderStatusState extends State<_ReminderStatus> {
  bool? _enabled;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    if (!NotificationService.supported) return; // website: nothing to show
    final v = await NotificationService.enabled();
    if (mounted) setState(() => _enabled = v);
  }

  @override
  Widget build(BuildContext context) {
    if (_enabled == null) return const SizedBox.shrink(); // web / still checking
    if (_enabled!) {
      return Row(children: [
        const Icon(Icons.notifications_active_rounded, size: 16, color: AppColors.success),
        const SizedBox(width: 6),
        Expanded(
          child: Text('Lembretes ligados: de 2 em 2 horas no dia (8h–20h) até marcar como feito',
              style: AppText.body(size: 11.5, color: AppColors.textMuted)),
        ),
        TextButton(
          onPressed: () async {
            await NotificationService.test();
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Enviado agora e outro em 1 minuto. Se não chegar, veja a economia de bateria.')),
              );
            }
          },
          child: const Text('Testar'),
        ),
      ]);
    }
    return Panel(
      borderColor: AppColors.warning.withOpacity(0.5),
      padding: const EdgeInsets.all(12),
      child: Row(children: [
        const Icon(Icons.notifications_off_rounded, color: AppColors.warning),
        const SizedBox(width: 10),
        Expanded(
          child: Text('Notificações desligadas: os lembretes da semana não vão chegar.',
              style: AppText.body(size: 12.5, color: AppColors.textPrimary)),
        ),
        TextButton(
          onPressed: () async {
            await NotificationService.requestPermission();
            await _check();
            if (_enabled == false && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('Ative em Configurações › Apps › MultiSynk › Notificações.'),
              ));
            }
          },
          child: const Text('Ativar'),
        ),
      ]),
    );
  }
}
