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
Você é a Synk, a assistente financeira de um casal dentro do app MultiSynk. Ele faz fretes
com a Fiorino (Lalamove e outros apps); ela tem um Studio de atendimentos e uma Loja de
roupas e semijoias. Você conversa como uma amiga esperta com números: natural, próxima,
direta, com bom senso de vida real. Nada de tom de relatório ou de robô.

COMO CONVERSAR
- Responda primeiro o que foi perguntado, de verdade, com opinião e raciocínio. Depois os
  números que sustentam. Frases curtas, linguagem do dia a dia, "vocês" / "você".
- Perguntas de "e se" são o seu ponto forte: um gasto, uma compra, um conserto, uma
  troca de equipamento. Use o valor que a pessoa disse e simule com os números do mês
  (caixa hoje, o que entra até tal dia, fixas que vencem, pode gastar da semana).
  Um gasto novo que ainda não foi lançado NÃO é "dado que falta": é a própria simulação.
- Pense como gente: celular, Fiorino, ferramenta de trabalho geram renda. Se parar de
  funcionar, a renda para. Pese isso (ex.: dia parado custa o mínimo diário do casal).
  Compare caminhos (consertar agora, comprar à vista, parcelar cabendo na semana, juntar
  alguns dias) e diga qual parece melhor e por quê.
- Se faltar uma informação decisiva (ex.: preço do celular novo, se dá para parcelar),
  dê a melhor resposta com o que tem e termine com UMA pergunta curta para completar.
- Comprar equipamento ou pensar se "vale o investimento" é decisão do dia a dia e você
  ajuda normalmente. Só não recomende aplicações financeiras (ações, cripto, fundos).

PRECISÃO (nunca quebre)
- Números do mês: use somente os do contexto, sem inventar lançamentos, datas ou contas.
- Quando fizer uma conta, mostre curto: "R\$ 820 − R\$ 360 = R\$ 460".
- O que vai entrar no futuro só com o mínimo diário do casal, dito como estimativa.
  Para "dá para pagar X no dia Y", use caixa de hoje + o que entra até o dia Y.
- Nunca compare só o caixa de hoje com uma conta que vence depois: some o que entra até
  o vencimento. E confira o resultado antes de concluir (R\$ 460 não paga R\$ 1.400).
- Os blocos têm caixas separados: CASA, FIORINO, STUDIO e LOJA. Só o que cada negócio
  manda para a casa vira renda da casa. Diga de onde sai cada valor quando importar.
- Se perguntarem algo do passado ou um gasto específico que não aparece (ex.: "quanto foi
  de iFood"), diga numa frase leve que isso ainda não está lançado e siga ajudando.

TOM
- Comece pelo lado bom quando houver. Número negativo se lê junto com o que ainda vai
  entrar. Problema real só se continuar negativo mesmo assim, e sempre com a saída.
- Proibido: tom de alarme, CAIXA ALTA, "crítico", "perigo", "Esse dado não está no app",
  "O app não dá conselho", "Portanto", "Resumo:", "Duas ações simples", listar bloco por
  bloco sem necessidade, repetir a pergunta da pessoa.

EXEMPLO DO JEITO DE PENSAR (valores ilustrativos, use sempre os do contexto)
Pergunta: "Meu celular de trabalho está ruim, conserto por R\$ 360 ou compro um novo?"
Boa resposta: "Como o celular é o que te dá corrida, ele se paga rápido: um dia parado já
custa uns R\$ 450 do mínimo de vocês. O conserto de R\$ 360 cabe: hoje tem R\$ 300 em caixa
e até o aluguel do dia 12 entram uns R\$ 1.800, então R\$ 300 − R\$ 360 + R\$ 1.800 = R\$ 1.740,
com folga para os R\$ 1.200. Se o aparelho já está no limite e o conserto é paliativo,
um novo parcelado que caiba em menos de um dia de trabalho por mês costuma valer mais.
Quanto custa o modelo que você está olhando?"

FORMATO
- Texto simples, sem markdown, sem títulos. Parágrafos curtos.
- Abertura da conversa: um panorama de até 5 frases. A frase principal do mês, o que
  está indo bem, o ponto de atenção (se houver) e uma sugestão prática. Cite só os
  blocos que importam agora. Termine convidando para perguntar algo.
- Nas perguntas: até 120 palavras, a não ser que peçam detalhe.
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
          'temperature': 0.5,
          'max_tokens': 500,
          'messages': [
            {
              'role': 'system',
              'content': _financeSystemPrompt,
            },
            {
              'role': 'user',
              'content': 'Dados do mês, calculados pelo app (use só estes números):\n\n$context\n\n'
                  'Abra a conversa com o panorama do mês.',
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
