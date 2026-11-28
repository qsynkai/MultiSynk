import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../logic/store_finance.dart';
import '../models/store.dart';
import '../models/studio_entry.dart';
import '../providers/store_provider.dart';
import '../providers/studio_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/ui.dart';
import 'store_sheets.dart';

final _brl = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
String _pct(double v) => '${(v * 100).round()}%';

IconData _kindIcon(String kind) => switch (kind) {
      'Bijuteria' => Icons.diamond_rounded,
      'Acessório' => Icons.shopping_bag_rounded,
      _ => Icons.checkroom_rounded,
    };

/// Card on the Studio screen that opens the Loja.
class StoreEntryCard extends ConsumerWidget {
  const StoreEntryCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(storeMonthProvider);
    final hasSales = m.paidSales.isNotEmpty;
    return Panel(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StoreScreen())),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          const IconTile(icon: Icons.checkroom_rounded, color: storeColor, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Loja', style: AppText.body(size: 14.5, color: AppColors.textPrimary, weight: FontWeight.w700)),
                Text(
                  hasSales
                      ? 'Vendeu ${_brl.format(m.revenue)} no mês · lucro ${_brl.format(m.profit)}'
                      : 'Roupas e bijuterias · caixa separado',
                  style: AppText.body(size: 12, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
        ],
      ),
    );
  }
}

class StoreScreen extends ConsumerWidget {
  const StoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(storeProvider);
    final studio = ref.watch(studioProvider);
    final month = ref.watch(storeMonthProvider);
    final now = DateTime.now();
    final expenses = studio.storeAndSharedExpenses;
    final invest = storeInvestment(store.sales, expenses, store.config);
    final stats = productStats(store.products, store.sales);
    final best = bestSellers(stats);
    final stale = staleProducts(stats, now);
    final tabs = openTabs(store.sales);
    final monthSales = store.sales.where((s) => s.date.year == now.year && s.date.month == now.month).toList();
    final monthExpenses = studio.storeExpenses.where((e) => e.date.year == now.year && e.date.month == now.month).toList();

    Widget pad(Widget child, {double top = AppSpace.md}) =>
        Padding(padding: EdgeInsets.fromLTRB(AppSpace.gutter, top, AppSpace.gutter, 0), child: child);

    return Scaffold(
      backgroundColor: AppColors.background,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showSaleSheet(context, ref),
        backgroundColor: storeColor,
        foregroundColor: AppColors.background,
        icon: const Icon(Icons.point_of_sale_rounded),
        label: const Text('Nova venda'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            ScreenHeader(
              leading: HeaderIconButton(icon: Icons.arrow_back_rounded, tooltip: 'Voltar', onTap: () => Navigator.pop(context)),
              title: 'Loja',
              subtitle: 'Roupas e bijuterias',
              action: Row(mainAxisSize: MainAxisSize.min, children: [
                HeaderIconButton(icon: Icons.calculate_rounded, tooltip: 'Calculadora de preço', onTap: () => showPriceCalculator(context, ref)),
                const SizedBox(width: 8),
                HeaderIconButton(icon: Icons.tune_rounded, tooltip: 'Configurar', onTap: () => showStoreConfigSheet(context, ref)),
              ]),
            ),

            // Ações rápidas
            pad(
              Wrap(spacing: 8, runSpacing: 8, children: [
                PillButton(label: 'Calculadora', icon: Icons.calculate_rounded, onTap: () => showPriceCalculator(context, ref)),
                PillButton(label: 'Nova peça', icon: Icons.add_rounded, primary: false, onTap: () => showProductSheet(context, ref)),
                PillButton(label: 'Gasto', icon: Icons.receipt_long_rounded, primary: false, onTap: () => showStoreExpenseSheet(context, ref)),
              ]),
              top: AppSpace.lg,
            ),

            // Lucro do mês
            pad(_MonthPanel(month: month, now: now)),

            // Números do mês
            if (month.paidSales.isNotEmpty)
              pad(StatRow(stats: [
                StatTile(label: 'Vendas', value: '${month.salesCount}', caption: 'ticket ${_brl.format(month.averageTicket)}'),
                StatTile(label: 'Peças', value: '${month.pieces}', caption: 'vendidas'),
                StatTile(label: 'Atendimento', value: _brl.format(month.fromAppointmentRevenue), color: storeColor,
                    caption: month.revenue > 0 ? '${_pct(month.fromAppointmentRevenue / month.revenue)} vendas' : null),
              ])),

            // Investimento recuperado
            pad(_InvestmentPanel(invest: invest)),

            // Fiado
            if (tabs.isNotEmpty) ...[
              pad(GroupLabel('Fiado em aberto', trailing: _brl.format(openTabsTotal(store.sales)), color: AppColors.warning), top: AppSpace.lg),
              pad(Panel(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                child: Column(children: [
                  for (var i = 0; i < tabs.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    _TabRow(group: tabs[i]),
                  ],
                ]),
              ), top: 0),
            ],

            // Estoque
            pad(GroupLabel('Peças', trailing: store.products.isEmpty ? null : 'estoque vale ${_brl.format(stockValue(store.products))}'), top: AppSpace.lg),
            pad(
              store.products.isEmpty
                  ? const Panel(child: EmptyState(icon: Icons.checkroom_rounded, title: 'Nenhuma peça ainda', hint: 'Use a calculadora para achar o preço e cadastre a peça.'))
                  : Panel(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                      child: Column(children: [
                        for (var i = 0; i < stats.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          _ProductRow(stat: stats[i], now: now),
                        ],
                      ]),
                    ),
              top: 0,
            ),

            // Mais vendidas / paradas
            if (best.isNotEmpty || stale.isNotEmpty)
              pad(Panel(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (best.isNotEmpty) ...[
                    Text('MAIS VENDIDAS', style: AppText.label()),
                    const SizedBox(height: 6),
                    for (final s in best) _MiniLine(Icons.trending_up_rounded, AppColors.success, s.product.name, '${s.sold} vendida${s.sold == 1 ? '' : 's'}'),
                  ],
                  if (best.isNotEmpty && stale.isNotEmpty) const Divider(height: 20),
                  if (stale.isNotEmpty) ...[
                    Text('PARADAS HÁ 30+ DIAS', style: AppText.label()),
                    const SizedBox(height: 6),
                    for (final s in stale.take(4))
                      _MiniLine(Icons.hourglass_bottom_rounded, AppColors.warning, s.product.name,
                          '${s.product.stock} un. · ${s.daysIdle(now)} dias'),
                    const SizedBox(height: 4),
                    Text('Boa hora para promoção ou para destacar no expositor.', style: AppText.body(size: 11.5, color: AppColors.textMuted)),
                  ],
                ]),
              )),

            // Vendas do mês
            pad(GroupLabel('Vendas do mês', trailing: '${month.salesCount} venda${month.salesCount == 1 ? '' : 's'}'), top: AppSpace.lg),
            pad(
              monthSales.isEmpty
                  ? Panel(child: Text('Nenhuma venda neste mês ainda.', style: AppText.body()))
                  : _SalesList(sales: monthSales),
              top: 0,
            ),

            // Gastos do mês
            pad(GroupLabel('Gastos da Loja no mês', trailing: _brl.format(monthExpenses.fold(0.0, (s, e) => s + e.amount))), top: AppSpace.lg),
            pad(
              monthExpenses.isEmpty
                  ? Panel(child: Text('Nenhum gasto da Loja neste mês.', style: AppText.body()))
                  : Panel(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                      child: Column(children: [
                        for (var i = 0; i < monthExpenses.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          _ExpenseRow(entry: monthExpenses[i]),
                        ],
                      ]),
                    ),
              top: 0,
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthPanel extends StatelessWidget {
  final StoreMonth month;
  final DateTime now;
  const _MonthPanel({required this.month, required this.now});

  @override
  Widget build(BuildContext context) {
    final m = month;
    final profitColor = m.profit >= 0 ? AppColors.success : AppColors.danger;
    return Panel(
      padding: const EdgeInsets.all(AppSpace.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('LUCRO DA LOJA EM ${DateFormat('MMMM', 'pt_BR').format(now).toUpperCase()}', style: AppText.label()),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(_brl.format(m.profit), style: AppText.money(34, weight: FontWeight.w700, color: m.paidSales.isEmpty ? AppColors.textPrimary : profitColor)),
          ),
          const SizedBox(height: 4),
          Text(
            m.paidSales.isEmpty
                ? 'Registre as vendas para ver o lucro de verdade (já descontando peça, taxa e gastos).'
                : 'Vendeu ${_brl.format(m.revenue)} · margem ${_pct(m.margin)}',
            style: AppText.body(size: 12.5, color: AppColors.textMuted),
          ),
          if (m.revenue > 0) ...[
            const SizedBox(height: AppSpace.lg),
            MonthMeter(
              fmt: _brl,
              segments: [
                MeterSegment('Peças', m.costOfGoods, AppColors.committed),
                MeterSegment('Taxas', m.fees, AppColors.textMuted),
                MeterSegment('Gastos', m.operatingExpenses.clamp(0, m.revenue).toDouble(), AppColors.spent),
                MeterSegment('Lucro', m.profit.clamp(0, double.infinity).toDouble(), AppColors.success),
              ],
            ),
          ],
          const SizedBox(height: AppSpace.md),
          const Divider(height: 1),
          ListRow(
            leading: const IconTile(icon: Icons.autorenew_rounded, color: AppColors.committed, size: 34),
            title: 'Reposição',
            detail: 'volta para comprar peças',
            trailing: Text(_brl.format(m.toRestock), style: AppText.figure(size: 14)),
          ),
          ListRow(
            leading: const IconTile(icon: Icons.shield_rounded, color: AppColors.accent, size: 34),
            title: 'Reserva da loja',
            detail: '${_pct(m.config.reservePercent)} do lucro · imprevistos',
            trailing: Text(_brl.format(m.toReserve), style: AppText.figure(size: 14)),
          ),
          ListRow(
            leading: const IconTile(icon: Icons.home_rounded, color: storeColor, size: 34),
            title: 'Retirada',
            detail: 'vai para casa',
            trailing: Text(_brl.format(m.withdrawal), style: AppText.figure(size: 14, color: storeColor)),
          ),
          if (m.operatingExpenses > 0 || m.merchPurchases > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                [
                  if (m.operatingExpenses > 0) 'gastos no mês ${_brl.format(m.operatingExpenses)}',
                  if (m.merchPurchases > 0) 'comprou ${_brl.format(m.merchPurchases)} em mercadoria',
                ].join(' · '),
                style: AppText.body(size: 11.5, color: AppColors.textMuted),
              ),
            ),
        ],
      ),
    );
  }
}

class _InvestmentPanel extends StatelessWidget {
  final StoreInvestment invest;
  const _InvestmentPanel({required this.invest});

  @override
  Widget build(BuildContext context) {
    final i = invest;
    if (i.invested <= 0 && i.recovered <= 0) return const SizedBox.shrink();
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: Text('INVESTIMENTO RECUPERADO', style: AppText.label())),
            Text(i.paidBack ? 'Pagou-se ✓' : _pct(i.progress.clamp(0, 1)),
                style: AppText.figure(size: 14, color: i.paidBack ? AppColors.success : storeColor)),
          ]),
          const SizedBox(height: 8),
          ProgressLine(value: i.progress.clamp(0.0, 1.0), color: i.paidBack ? AppColors.success : storeColor),
          const SizedBox(height: 8),
          Text(
            i.paidBack
                ? 'Investiu ${_brl.format(i.invested)} e já voltou ${_brl.format(i.recovered)}. A loja se pagou.'
                : 'Investiu ${_brl.format(i.invested)} (peças + estrutura + gastos) · voltou ${_brl.format(i.recovered)} · faltam ${_brl.format(i.missing)}',
            style: AppText.body(size: 12, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

class _ProductRow extends ConsumerWidget {
  final ProductStat stat;
  final DateTime now;
  const _ProductRow({required this.stat, required this.now});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = stat.product;
    final out = p.stock <= 0;
    final idle = !out && stat.daysIdle(now) >= 30;
    return ListRow(
      onTap: () => showProductSheet(context, ref, product: p),
      leading: IconTile(icon: _kindIcon(p.kind), color: out ? AppColors.textMuted : storeColor, size: 36),
      title: p.name,
      detail: [
        if (p.variant.isNotEmpty) p.variant,
        out ? 'esgotada' : '${p.stock} em estoque',
        'margem ${_pct(p.margin)}',
        if (idle) 'parada',
      ].join(' · '),
      detailColor: out ? AppColors.danger : (idle ? AppColors.warning : null),
      muted: out,
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(_brl.format(p.price), style: AppText.figure(size: 14)),
        if (!out)
          IconButton(
            tooltip: 'Vender',
            visualDensity: VisualDensity.compact,
            onPressed: () => showSaleSheet(context, ref, start: p),
            icon: const Icon(Icons.add_shopping_cart_rounded, size: 20, color: storeColor),
          ),
      ]),
    );
  }
}

class _MiniLine extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String value;
  const _MiniLine(this.icon, this.color, this.title, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 8),
        Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.body(size: 13, color: AppColors.textPrimary))),
        Text(value, style: AppText.body(size: 12, color: AppColors.textMuted)),
      ]),
    );
  }
}

/// Sales grouped by sale (group id), newest first.
class _SalesList extends ConsumerWidget {
  final List<StoreSale> sales;
  const _SalesList({required this.sales});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = <String, List<StoreSale>>{};
    for (final s in sales) {
      groups.putIfAbsent(s.groupId, () => []).add(s);
    }
    final list = groups.values.toList()..sort((a, b) => b.first.date.compareTo(a.first.date));
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      child: Column(children: [
        for (var i = 0; i < list.length; i++) ...[
          if (i > 0) const Divider(height: 1),
          _SaleRow(group: list[i]),
        ],
      ]),
    );
  }
}

class _SaleRow extends ConsumerWidget {
  final List<StoreSale> group;
  const _SaleRow({required this.group});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final first = group.first;
    final gross = group.fold(0.0, (s, e) => s + e.gross);
    final profit = group.fold(0.0, (s, e) => s + e.profit);
    final pieces = group.fold(0, (s, e) => s + e.quantity);
    return Dismissible(
      key: Key('sale-${first.groupId}'),
      direction: DismissDirection.endToStart,
      background: Container(alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 16), child: const Icon(Icons.delete_outline_rounded, color: AppColors.danger)),
      confirmDismiss: (_) => showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Desfazer venda?'),
          content: Text('${_brl.format(gross)} sai das vendas e as peças voltam para o estoque.', style: AppText.body()),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
            TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Desfazer', style: TextStyle(color: AppColors.danger))),
          ],
        ),
      ),
      onDismissed: (_) => ref.read(storeProvider.notifier).deleteSale(first.groupId),
      child: ListRow(
        leading: DateTile(date: first.date),
        title: group.length == 1 ? '${first.quantity > 1 ? '${first.quantity}× ' : ''}${first.name}' : '$pieces peças · ${first.name} +${group.length - 1}',
        detail: [
          first.pay == StorePay.credito && first.installments > 1 ? 'Crédito ${first.installments}×' : first.pay.label,
          if (first.clientName != null) first.clientName!,
          if (!first.isPaid) 'a receber',
          'lucro ${_brl.format(profit)}',
        ].join(' · '),
        detailColor: first.isPaid ? null : AppColors.warning,
        trailing: Text(_brl.format(gross), style: AppText.figure(size: 14, color: first.isPaid ? AppColors.success : AppColors.warning)),
      ),
    );
  }
}

class _TabRow extends ConsumerWidget {
  final List<StoreSale> group;
  const _TabRow({required this.group});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final first = group.first;
    final total = group.fold(0.0, (s, e) => s + e.gross);
    final days = DateTime.now().difference(first.date).inDays;
    return ListRow(
      leading: const IconTile(icon: Icons.person_rounded, color: AppColors.warning, size: 34),
      title: first.clientName ?? 'Cliente',
      detail: '${group.map((s) => s.name).join(', ')} · há $days dia${days == 1 ? '' : 's'}',
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(_brl.format(total), style: AppText.figure(size: 14, color: AppColors.warning)),
        const SizedBox(width: 4),
        TextButton(
          onPressed: () => ref.read(storeProvider.notifier).markPaid(first.groupId),
          child: const Text('Recebi'),
        ),
      ]),
    );
  }
}

class _ExpenseRow extends ConsumerWidget {
  final StudioEntry entry;
  const _ExpenseRow({required this.entry});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Dismissible(
      key: Key('store-exp-${entry.id}'),
      direction: DismissDirection.endToStart,
      background: Container(alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 16), child: const Icon(Icons.delete_outline_rounded, color: AppColors.danger)),
      confirmDismiss: (_) => showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Apagar gasto?'),
          content: Text('"${entry.description}"${entry.cardId != null ? ' — também sai da fatura do cartão' : ''}.', style: AppText.body()),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
            TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Apagar', style: TextStyle(color: AppColors.danger))),
          ],
        ),
      ),
      onDismissed: (_) => ref.read(studioProvider.notifier).deleteEntry(entry.id),
      child: ListRow(
        leading: DateTile(date: entry.date),
        title: entry.description,
        detail: [entry.category ?? 'Gasto', if (entry.cardId != null) 'no cartão'].join(' · '),
        trailing: AmountText(value: entry.amount, income: false, fmt: _brl),
      ),
    );
  }
}
