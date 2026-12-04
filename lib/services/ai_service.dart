import 'dart:convert';
import 'package:intl/intl.dart';
import '../models/task.dart';
import '../models/shopping_item.dart';
import 'supabase_service.dart';

class AiService {
  static const String _model = 'gpt-4.1';

  static bool get _available => SupabaseService.isSignedIn;

  /// All AI calls go through the Supabase `ai-proxy` Edge Function, which holds
  /// the OpenAI key as a server-side secret. The key is never shipped in the app.
  static Future<Map<String, dynamic>?> _chat(Map<String, dynamic> body) async {
    if (!SupabaseService.isSignedIn) return null;
    final res = await SupabaseService.client.functions.invoke('ai-proxy', body: body);
    final data = res.data;
    return data is Map<String, dynamic> ? data : jsonDecode(data as String);
  }

  static Future<List<Task>> analyzePriorities(List<Task> tasks) async {
    if (tasks.isEmpty) return tasks;
    if (!_available) return tasks;

    final taskList = tasks
        .map((t) => '- ID:${t.id} | ${t.title}'
            '${t.description != null ? " (${t.description})" : ""}'
            '${t.dueDate != null ? " | prazo: ${t.dueDate!.day}/${t.dueDate!.month}" : ""}')
        .join('\n');

    try {
      final data = await _chat({
          'model': _model,
          'temperature': 0.3,
          'max_tokens': 1024,
          'messages': [
            {
              'role': 'system',
              'content': 'Você é um assistente de produtividade para pessoas com TDAH. '
                  'Analise tarefas e defina prioridades com base em urgência real, '
                  'impacto financeiro, prazo e consequências de atraso. '
                  'Responda SEMPRE em JSON válido, sem texto extra.',
            },
            {
              'role': 'user',
              'content': '''Analise estas tarefas e defina a prioridade de cada uma.

Tarefas:
$taskList

Responda neste formato JSON:
{
  "tasks": [
    {"id": "ID_DA_TAREFA", "priority": "urgent|high|medium|low", "reason": "motivo em 1 frase curta em português"}
  ]
}

Foque no que a pessoa NÃO pode esquecer. Seja direto e objetivo.''',
            },
          ],
      });

      if (data != null) {
        final content = data['choices'][0]['message']['content'] as String;

        final cleanContent = content
            .replaceAll('```json', '')
            .replaceAll('```', '')
            .trim();

        final jsonData = jsonDecode(cleanContent);
        final aiTasks = jsonData['tasks'] as List;

        return tasks.map((task) {
          final aiTask = aiTasks.firstWhere(
            (at) => at['id'] == task.id,
            orElse: () => null,
          );
          if (aiTask == null) return task;
          return task.copyWith(
            aiPriority: TaskPriority.values.byName(aiTask['priority']),
            aiReason: aiTask['reason'],
          );
        }).toList();
      }
    } catch (_) {}

    return tasks;
  }

  /// The month's numbers as text, sent as the background of the finance conversation.
  static String financialContext({
    required double monthIncome,
    required double fiorinoMonthAvailable,
    required double studioMonthProlabore,
    required double monthExpenses,
    required double weekExpenses,
    required double pendingReceivables,
    required double pendingFixed,
    required double weeklyBudget,
    required int weeksUntilMonthEnd,
    required List<Map<String, dynamic>> activeFixed,
    required double cardTotal,
    double dailyMin = 0,
    double cashOnHand = 0,
    double expectedIncome = 0,
    int workdaysLeft = 0,
    double projectedEnd = 0,
  }) {
    final fmt = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
    final now = DateTime.now();
    final monthName = DateFormat('MMMM', 'pt_BR').format(now);
    final daysLeft = DateTime(now.year, now.month + 1, 0).difference(now).inDays;

    final fixedLines = activeFixed.isEmpty
        ? '  (nenhuma cadastrada)'
        : activeFixed.map((fe) {
            final daysUntilDue = (fe['due_day'] as int) - now.day;
            final dueSoon = daysUntilDue >= 0 && daysUntilDue <= 5;
            final applied = fe['applied'] as bool;
            return '  • ${fe['name']}: ${fmt.format(fe['amount'])} | vence dia ${fe['due_day']}'
                '${dueSoon ? ' (em $daysUntilDue dias)' : ''}'
                ' | ${applied ? 'já lançada' : 'ainda não lançada'}';
          }).join('\n');

    final context = '''
Data: ${now.day}/${now.month}/${now.year} — $monthName ($daysLeft dias restantes)

=== RECEITAS DO MÊS ===
• Pessoal (Finance): ${fmt.format(monthIncome - fiorinoMonthAvailable - studioMonthProlabore)}
• Fiorino (disponível após cofrinhos): ${fmt.format(fiorinoMonthAvailable)}
• Studio pró-labore: ${fmt.format(studioMonthProlabore)}
• Total receita mês: ${fmt.format(monthIncome)}
• A receber (pendente): ${fmt.format(pendingReceivables)}

=== DESPESAS DO MÊS ===
• Gastos registrados: ${fmt.format(monthExpenses)}
• Gastos desta semana: ${fmt.format(weekExpenses)}
• Faturas de cartão (ciclo atual): ${fmt.format(cardTotal)}

=== DESPESAS FIXAS ATIVAS ===
$fixedLines
• Total fixas pessoais pendentes: ${fmt.format(pendingFixed)}

=== ORÇAMENTO ===
• Disponível real (após fixas): ${fmt.format(monthIncome + pendingReceivables - monthExpenses - pendingFixed)}
• Semanas até fim do mês: $weeksUntilMonthEnd
• Pode gastar esta semana: ${fmt.format(weeklyBudget)}
• Em caixa hoje: ${fmt.format(cashOnHand)}

=== RITMO DO CASAL ===
${dailyMin > 0 ? '''• O casal faz no mínimo ${fmt.format(dailyMin)} por dia de trabalho (segunda a sábado)
• Dias de trabalho até o fim do mês: $workdaysLeft
• Ainda deve entrar, no mínimo: ${fmt.format(expectedIncome)}
• Fechamento previsto (caixa + o que vai entrar − fixas pendentes): ${fmt.format(projectedEnd)}''' : '• Mínimo diário não informado'}

Importante: a renda é diária (Fiorino e Studio). "Pode gastar" e "em caixa" só contam o
dinheiro que já entrou, então ficam negativos no começo da semana/mês e se recuperam
com as próximas entradas. Isso é normal e esperado.
''';
    return context;
  }

  /// Conversation about the month. With no [turns] it opens with the analysis; afterwards
  /// [turns] holds the exchange so far (analysis, questions and answers), oldest first, and
  /// the last one is the user's new question. Returns the reply text.
  static Future<String> financialChat(String context, List<({bool fromUser, String text})> turns) async {
    if (!_available) return 'Entre na sua conta (ícone de nuvem) para usar a IA.';
    // Long conversations keep only the latest exchanges (the numbers always go along).
    final recent = turns.length > 12 ? turns.sublist(turns.length - 12) : turns;
    try {
      final data = await _chat({
          'model': _model,
          'temperature': 0.4,
          'max_tokens': 600,
          'messages': [
            {
              'role': 'system',
              'content': 'Você é um consultor financeiro do casal, calmo e encorajador, que fala '
                  'como um amigo que entende de dinheiro. O casal tem renda diária (Fiorino e Studio) '
                  'e usa o app para se organizar e progredir. '
                  'Comece pelo que está indo bem. Leia números negativos à luz do que ainda vai '
                  'entrar no ritmo do casal (mínimo por dia × dias de trabalho restantes): se o '
                  'fechamento previsto é positivo, diga com clareza que o mês está no caminho. '
                  'Só trate algo como problema se continuar negativo mesmo com o que vai entrar, e '
                  'mesmo assim proponha a saída (quantos dias de trabalho cobrem, que extra segurar). '
                  'Nunca use tom de alarme, letras maiúsculas de alerta ou palavras como "crítico", '
                  '"perigo" ou "urgente". Seja específico com valores e realista: não invente dinheiro. '
                  'Na primeira resposta (a análise), termine com 2 ações simples para os próximos '
                  'dias, em no máximo 4 parágrafos curtos. Depois disso o casal vai tirar dúvidas: '
                  'responda direto ao que foi perguntado, em 1 a 3 parágrafos curtos, usando os '
                  'números do contexto e fazendo as contas quando ajudar (ex.: "se gastar X hoje, '
                  'quanto sobra?", "dá para pagar Y esta semana?"). Se faltar um dado, diga qual '
                  'e responda com o que dá para saber. Sem markdown, só texto.',
            },
            {
              'role': 'user',
              'content': 'Analise nossa situação financeira atual:\n\n$context',
            },
            for (final t in recent) {'role': t.fromUser ? 'user' : 'assistant', 'content': t.text},
          ],
      });

      if (data != null) {
        return data['choices'][0]['message']['content'] as String;
      }
      return 'Não foi possível responder agora. Tente novamente.';
    } catch (_) {
      return 'Erro ao conectar com a IA. Verifique sua conexão.';
    }
  }

  static Future<List<ShoppingItem>> analyzeShoppingPriorities(List<ShoppingItem> items) async {
    if (items.isEmpty) return items;
    if (!_available) return items;

    final list = items
        .map((i) => '- ID:${i.id} | ${i.description}'
            ' (qtd: ${i.quantity})'
            '${i.estimatedPrice != null ? " | estimado: R\$${i.estimatedPrice!.toStringAsFixed(2)}" : ""}'
            ' | categoria: ${i.category.name}')
        .join('\n');

    try {
      final data = await _chat({
          'model': _model,
          'temperature': 0.3,
          'max_tokens': 1024,
          'messages': [
            {
              'role': 'system',
              'content': 'Você é um assistente financeiro para pessoas com TDAH. '
                  'Analise itens de compra e defina prioridade real: '
                  'urgent = precisa urgente/falta em casa, high = importante mas pode esperar alguns dias, '
                  'medium = bom ter, low = desejo/não essencial. '
                  'Responda SEMPRE em JSON válido, sem texto extra.',
            },
            {
              'role': 'user',
              'content': '''Analise estes itens da lista de compras e defina a prioridade de cada um.

Itens:
$list

Responda neste formato JSON:
{
  "items": [
    {"id": "ID_DO_ITEM", "priority": "urgent|high|medium|low", "reason": "motivo em 1 frase curta em português"}
  ]
}''',
            },
          ],
      });

      if (data != null) {
        final content = data['choices'][0]['message']['content'] as String;
        final cleanContent = content.replaceAll('```json', '').replaceAll('```', '').trim();
        final jsonData = jsonDecode(cleanContent);
        final aiItems = jsonData['items'] as List;

        return items.map((item) {
          final ai = aiItems.firstWhere((a) => a['id'] == item.id, orElse: () => null);
          if (ai == null) return item;
          return item.copyWith(
            aiPriority: ShoppingPriority.values.byName(ai['priority']),
            aiReason: ai['reason'],
          );
        }).toList();
      }
    } catch (_) {}

    return items;
  }
}
