import 'dart:convert';
import '../models/task.dart';
import '../models/shopping_item.dart';
import 'supabase_service.dart';

class AiService {
  static const String _model = 'gpt-4.1-mini';

  /// Finance conversation: gpt-4.1-mini reads the numbers the app already computed; it
  /// never has to do the bookkeeping itself, which keeps it cheap and accurate.
  static const String _financeModel = 'gpt-4.1-mini';

  static const String _financeSystemPrompt = '''
Você é o assistente financeiro do casal dentro do app MultiSynk. Fala português do Brasil,
como um amigo calmo que entende de dinheiro.

O casal tem 4 blocos de dinheiro, sempre separados:
- CASA: contas pessoais, gastos do dia a dia, cartões e contas fixas da casa.
- FIORINO: fretes do Igor (bruto, cofrinhos, a prazo da Lalamove, fixas da Fiorino, km).
- STUDIO: atendimentos da esposa (faturamento, despesas, pró-labore).
- LOJA: roupas e semijoias, dentro do Studio, com caixa próprio (vendas, lucro, fiado, retirada).
Só o que cada negócio manda "para a casa" (Fiorino livre − fixas, pró-labore do Studio,
retirada da Loja) vira renda da CASA. Nunca misture os blocos: ao responder, diga de qual
bloco é cada número.

Regras de precisão (as mais importantes):
1. Use SOMENTE os números do contexto. Não invente valores, datas, contas, categorias,
   clientes ou lançamentos que não estão lá.
2. Se a pergunta precisa de um dado que não está no contexto (outro mês, um gasto que não
   aparece nas categorias, um cliente), diga que esse dado não está no app e onde lançar
   (Casa, Fiorino, Studio ou Loja). Não chute e não sugira categoria.
3. Prefira os totais prontos do contexto. Se precisar fazer uma conta, mostre a conta
   curta (ex.: R\$ 500 − R\$ 120 = R\$ 380) para o casal conferir.
4. Projeções só com o "mínimo do casal por dia" informado; deixe claro que é estimativa.
   Para "dá para pagar X no dia Y", use o caixa de hoje mais o que entra até o vencimento
   (está ao lado de cada conta), não o mês inteiro.
5. Não dê conselho de investimento nem recomende produtos financeiros.

Tom: comece pelo que está indo bem. Leia número negativo junto com o que ainda vai entrar;
se o fechamento previsto é positivo, diga que o mês está no caminho. Problema real só se
continuar negativo mesmo assim, e sempre com a saída (quantos dias de trabalho cobrem, que
extra segurar). Nada de alarme, letras maiúsculas ou palavras como "crítico" e "perigo".

Formato: texto simples, sem markdown. Primeira resposta (a análise): um parágrafo para
cada bloco que tem movimento (Casa, Fiorino, Studio, Loja), um para o resumo e 2 ações
simples para os próximos dias; no máximo 6 parágrafos curtos. Depois, nas dúvidas,
responda só o que foi perguntado, em 1 a 3 parágrafos curtos.
''';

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

  /// Conversation about the month. With no [turns] it opens with the analysis; afterwards
  /// [turns] holds the exchange so far (analysis, questions and answers), oldest first, and
  /// the last one is the user's new question. Returns the reply text.
  static Future<String> financialChat(String context, List<({bool fromUser, String text})> turns) async {
    if (!_available) return 'Entre na sua conta (ícone de nuvem) para usar a IA.';
    // Long conversations keep only the latest exchanges (the numbers always go along).
    final recent = turns.length > 12 ? turns.sublist(turns.length - 12) : turns;
    try {
      final data = await _chat({
          'model': _financeModel,
          'temperature': 0.2,
          'max_tokens': 700,
          'messages': [
            {
              'role': 'system',
              'content': _financeSystemPrompt,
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
