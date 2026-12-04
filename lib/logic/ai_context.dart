import 'package:intl/intl.dart';
import '../models/fixed_expense.dart';
import '../models/receivable.dart';
import '../models/transaction.dart';
import '../providers/finance_provider.dart';
import '../providers/fiorino_provider.dart';
import '../providers/fixed_expense_provider.dart';
import '../providers/store_provider.dart';
import '../providers/studio_provider.dart';
import 'budget.dart';
import 'fiorino_fuel.dart';
import 'outlook.dart';
import 'store_finance.dart';

final _fmt = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$');
String _m(num v) => _fmt.format(v);

bool _inMonth(DateTime d, DateTime m) => d.year == m.year && d.month == m.month;
bool _upToToday(DateTime d, DateTime now) => !d.isAfter(DateTime(now.year, now.month, now.day, 23, 59, 59));

/// Working days (Mon–Sat) from today up to [day] of this month, both included.
int _workdaysUntil(DateTime now, int day) {
  var n = 0;
  for (var d = now.day; d <= day; d++) {
    if (DateTime(now.year, now.month, d).weekday != DateTime.sunday) n++;
  }
  return n;
}

String _fixedLines(List<FixedExpense> list, Set<String> paid, DateTime now, {double dailyMin = 0}) {
  if (list.isEmpty) return '  (nenhuma cadastrada)';
  final sorted = [...list]..sort((a, b) => a.dueDay.compareTo(b.dueDay));
  return sorted.map((e) {
    final state = paid.contains(e.id) ? 'paga' : (now.day > e.dueDay ? 'atrasada' : 'a pagar');
    final until = state == 'a pagar' && dailyMin > 0 ? _workdaysUntil(now, e.dueDay) : 0;
    return '  - ${e.description}: ${_m(e.amount)}, vence dia ${e.dueDay}, $state'
        '${until > 0 ? ' (até o vencimento: $until dias de trabalho, no mínimo ${_m(until * dailyMin)} de entrada)' : ''}';
  }).join('\n');
}

/// Everything the AI may use, already computed and split into CASA, FIORINO, STUDIO and
/// LOJA. The AI only reads these numbers: every total it could need is here, so it never
/// has to add up raw entries (which is where models make things up).
String buildAiContext({
  required DateTime now,
  required FinanceState finance,
  required FiorinoState fiorino,
  required StudioState studio,
  required StoreState store,
  required StoreMonth storeNow,
  required FixedExpenseState fixed,
  required BudgetSnapshot budget,
  required double cardTotal,
  required double cashOnHand,
  required double transferredToSavings,
  required double reservePercent,
  required double yearSaved,
  required double dailyMin,
  required MonthOutlook outlook,
}) {
  final paid = fixed.paidIds(now.year, now.month);
  final monthEnd = DateTime(now.year, now.month + 1, 0);

  // ── CASA ──
  final casaTx = finance.transactions.where((t) => _inMonth(t.date, now) && t.studioEntryId == null).toList();
  final casaIncome = casaTx.where((t) => t.type == TransactionType.income).fold(0.0, (s, t) => s + t.amount);
  final byCategory = <String, double>{};
  for (final t in casaTx.where((t) => t.type == TransactionType.expense && _upToToday(t.date, now))) {
    final c = (t.category == null || t.category!.isEmpty) ? 'Sem categoria' : t.category!;
    byCategory[c] = (byCategory[c] ?? 0) + t.amount;
  }
  final cats = byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  final casaSpent = byCategory.values.fold(0.0, (s, v) => s + v);
  final receivables = finance.receivables.where((r) => r.status != ReceivableStatus.received).toList();

  // ── FIORINO ──
  final fio = fiorino.thisMonthEntries;
  final fioDays = fio.length;
  final fioFree = fiorino.monthAvailableReceived;
  final fioFixed = fixed.fiorinoTotal;
  final fuel = fuelSummary(fio, fiorino.config);

  // ── STUDIO (atendimentos) ──
  final studioDays = studio.thisMonthEntries.where((e) => e.isRevenue).map((e) => DateTime(e.date.year, e.date.month, e.date.day)).toSet().length;

  // ── LOJA ──
  final openFiado = openTabsTotal(store.sales);

  final houseIncome = budget.monthIncome;
  return '''
Hoje: ${DateFormat("EEEE, dd/MM/yyyy", 'pt_BR').format(now)}. Fim do mês: ${DateFormat('dd/MM').format(monthEnd)}.
Valores do mês corrente, calculados pelo app. Use somente estes números.

=== RESUMO DA CASA (tudo junto) ===
- Renda da casa que já entrou no mês: ${_m(houseIncome)}
  = Casa ${_m(casaIncome)} + Fiorino para casa ${_m(fioFree - fioFixed)} + Studio pró-labore ${_m(studio.monthProlabore)} + Loja retirada ${_m(storeNow.withdrawal)}
- Gastos da casa no mês (inclui fixas pagas): ${_m(budget.monthExpenses)}
- Contas fixas da casa ainda a pagar: ${_m(budget.pendingFixed)}
- Faturas de cartão que vencem este mês (ou atrasadas) ainda a pagar: ${_m(budget.pendingCards)}
- Guardar ${(reservePercent * 100).round()}% da sobra: ${_m(budget.reserve)} (já transferido para a caixinha: ${_m(transferredToSavings)})
- Em caixa hoje (entrou − saiu − caixinha): ${_m(cashOnHand)}
- Pode gastar esta semana: ${_m(budget.weeklyBudget)} (semanas restantes: ${budget.weeksLeft})
- Livre no mês depois de gastos, fixas e guardado: ${_m(budget.spendable)}
- Guardado no ano até agora: ${_m(yearSaved)}
${dailyMin > 0 ? '''- Mínimo do casal por dia de trabalho (seg–sáb): ${_m(dailyMin)}
- Dias de trabalho restantes no mês: ${outlook.workdaysLeft}
- Ainda deve entrar, no mínimo: ${_m(outlook.expected)}${outlook.netShare < 0.999 ? ' (já sem os cofrinhos: ${_m(outlook.grossExpected)} brutos, ${((1 - outlook.netShare) * 100).round()}% ficam nos cofrinhos)' : ' (cofrinhos desligados: o bruto vai todo para a casa)'}
- Fechamento previsto (caixa + o que vai entrar − fixas a pagar da Casa − faturas do mês a pagar − fixas do Studio/Loja ainda não lançadas; as da Fiorino já saíram do caixa): ${_m(outlook.projectedEnd)}''' : '- Mínimo diário do casal: não informado (não projete entradas futuras)'}

=== CASA (contas pessoais) ===
- Receitas lançadas na Casa: ${_m(casaIncome)}
- Gastos lançados até hoje: ${_m(casaSpent)}
- Gastos por categoria:
${cats.isEmpty ? '  (nenhum gasto lançado)' : cats.take(8).map((e) => '  - ${e.key}: ${_m(e.value)}').join('\n')}
- Contas fixas da casa:
${_fixedLines(fixed.personalExpenses, paid, now, dailyMin: dailyMin)}
- Faturas de cartão deste mês ainda a pagar: ${_m(budget.pendingCards)} (já descontadas do livre do mês)
- Total ainda devido nos cartões, incluindo a fatura aberta que vence nos próximos meses: ${_m(cardTotal)}
- A receber pendente: ${receivables.isEmpty ? 'nada' : '${_m(receivables.fold(0.0, (s, r) => s + r.amountToReceive))} (${receivables.length} item${receivables.length > 1 ? 's' : ''})'}

=== FIORINO (fretes) ===
- Dias lançados no mês: $fioDays${fioDays > 0 ? ', média ${_m(fiorino.monthEarned / fioDays)} por dia' : ''}
- Faturamento bruto do mês: ${_m(fiorino.monthEarned)}
- Cofrinhos separados do bruto: segurança ${_m(fiorino.monthToSafety)}, manutenção ${_m(fiorino.monthToMaintenance)}, combustível ${_m(fiorino.monthToFuel)}
- Livre já recebido: ${_m(fioFree)}
- A receber a prazo (Lalamove, ainda não sacado): ${_m(fiorino.pendingTotal)}
- Gastos fixos da Fiorino:
${_fixedLines(fixed.fiorinoExpenses, paid, now)}
- Total das fixas da Fiorino: ${_m(fioFixed)}
- Vai para a casa (livre − fixas): ${_m(fioFree - fioFixed)}
- Lançou hoje: ${fiorino.todayEntry != null ? 'sim, ${_m(fiorino.todayEntry!.amount)}' : 'não'}
${fuel.hasData ? '''- Km rodados no mês: ${fuel.km.toStringAsFixed(0)} km em ${fuel.days.length} dias
- Gasolina estimada pelos km: ${_m(fuel.cost)} (${_m(fuel.avgCostPerDay)}/dia); cofrinho de combustível do mês: ${_m(fiorino.monthToFuel)} (${fiorino.monthToFuel >= fuel.cost ? 'cobre a gasolina' : 'falta ${_m(fuel.cost - fiorino.monthToFuel)} para cobrir'})
- Bruto dos dias com km menos a gasolina estimada: ${_m(fuel.netAfterFuel)}''' : '- Km: não lançados neste mês (sem estimativa de gasolina)'}
- Observação: o "livre" já é o que sobra depois de todos os cofrinhos, inclusive o de combustível.

=== STUDIO (atendimentos) ===
- Dias com atendimento no mês: $studioDays
- Faturamento dos atendimentos: ${_m(studio.monthRevenue)}
- Despesas do Studio: ${_m(studio.monthExpenses)}
- Reservas separadas do faturamento: segurança ${_m(studio.monthToSafety)}, poupança ${_m(studio.monthToSavings)}
- Pró-labore (vai para a casa): ${_m(studio.monthProlabore)}
- Lançou atendimento hoje: ${studio.hasTodayRevenue ? 'sim' : 'não'}
- Contas fixas do Studio:
${_fixedLines(fixed.studioExpenses, paid, now)}

=== LOJA (roupas e semijoias, dentro do Studio) ===
- Vendas recebidas no mês: ${storeNow.salesCount} vendas, ${storeNow.pieces} peças, ${_m(storeNow.revenue)}
- Custo das peças vendidas: ${_m(storeNow.costOfGoods)}; taxas: ${_m(storeNow.fees)}; gastos da loja: ${_m(storeNow.operatingExpenses)}
- Compras de mercadoria no mês: ${_m(storeNow.merchPurchases)}
- Lucro do mês: ${_m(storeNow.profit)}
- Separado para repor peças: ${_m(storeNow.toRestock)}; reserva da loja: ${_m(storeNow.toReserve)}
- Retirada para a casa: ${_m(storeNow.withdrawal)}
- Fiado em aberto (vendido e ainda não recebido): ${_m(openFiado)}

Como o app funciona: compra no cartão conta no mês em que a fatura vence (não no dia da
compra); fatura paga vira gasto, fatura não paga fica em "a pagar". Fiorino e Studio têm renda diária. "Pode gastar" e "em caixa" só
contam dinheiro que já entrou, então ficam negativos no começo da semana/mês e se recuperam
com as próximas entradas. Fiorino, Studio e Loja têm caixa próprio; só o que "vai para a casa"
entra na renda da casa.
''';
}
