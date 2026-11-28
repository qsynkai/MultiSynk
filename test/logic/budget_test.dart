import 'package:flutter_test/flutter_test.dart';
import 'package:multisynk/logic/budget.dart';
import 'package:multisynk/models/fixed_expense.dart';
import 'package:multisynk/models/receivable.dart';
import 'package:multisynk/models/transaction.dart';

Transaction tx(String id, double amount, DateTime date,
        {TransactionType type = TransactionType.expense, String? vehicleId}) =>
    Transaction(id: id, description: id, amount: amount, type: type, date: date, vehicleId: vehicleId);

Receivable rec(String id, double expected, DateTime date,
        {ReceivableStatus status = ReceivableStatus.pending, double? received}) =>
    Receivable(id: id, description: id, expectedAmount: expected, receivedAmount: received, expectedDate: date, status: status);

void main() {
  // Wednesday, 14 Oct 2026 15:00. The week started Monday the 12th; October has 31 days.
  final now = DateTime(2026, 10, 14, 15);

  group('computeBudget', () {
    final transactions = [
      tx('salary', 5000, DateTime(2026, 10, 5), type: TransactionType.income),
      tx('early-month', 1000, DateTime(2026, 10, 3)),
      tx('monday', 200, DateTime(2026, 10, 13)),
      tx('today', 100, DateTime(2026, 10, 14, 10)),
      tx('installment-2-later-this-month', 300, DateTime(2026, 10, 20)),
      tx('installment-3-next-month', 300, DateTime(2026, 11, 14)),
      tx('fiorino-fuel', 500, DateTime(2026, 10, 13), vehicleId: 'fiorino-001'),
      tx('meriva-fuel', 50, DateTime(2026, 10, 13), vehicleId: 'meriva-001'),
      tx(fixedExpenseTransactionId('rent', now), 400, DateTime(2026, 10, 1)),
      tx('last-month', 999, DateTime(2026, 9, 30)),
    ];
    final receivables = [
      rec('due-this-month', 1000, DateTime(2026, 10, 25)),
      rec('due-in-december', 2000, DateTime(2026, 12, 1)),
      rec('overdue-partial', 500, DateTime(2026, 9, 10), status: ReceivableStatus.partial, received: 300),
      rec('already-received', 700, DateTime(2026, 10, 2), status: ReceivableStatus.received, received: 700),
    ];
    final fixed = [
      const FixedExpense(id: 'rent', description: 'Aluguel', amount: 400, scope: 'personal'),
      const FixedExpense(id: 'internet', description: 'Internet', amount: 150, scope: 'personal'),
      const FixedExpense(id: 'old', description: 'Cancelado', amount: 999, scope: 'personal', isActive: false),
    ];

    final b = computeBudget(
      now: now,
      transactions: transactions,
      receivables: receivables,
      personalFixed: fixed,
      fiorinoMonthAvailable: 600,
      studioMonthProlabore: 400,
    );

    test('month income = personal + Fiorino available + Studio pró-labore', () {
      expect(b.monthIncome, 6000);
    });

    test('month expenses include later installments of this month but not next month, nor the Fiorino', () {
      expect(b.monthExpenses, 1000 + 200 + 100 + 300 + 50 + 400);
    });

    test('week spending covers Monday..today only (no future installments)', () {
      expect(b.weekSpent, 200 + 100 + 50);
    });

    test('receivables: only money due up to the end of this month, net of what was received', () {
      expect(b.receivablesDue, 1000 + 200);
    });

    test('pending fixed: active and not yet applied this month', () {
      expect(b.pendingFixed, 150);
    });

    test('weekly budget splits the money as it stood at the start of the week', () {
      expect(b.weeksLeft, 3);
      expect(b.available, 6000 + 1200 - 2050 - 150); // projection (Planejamento)
      expect(b.safeAvailable, 6000 - 2050 - 150); // receivables only count once received
      expect(b.weeklyBudget, 1033.33); // (3800 + 350) / 3 - 350
      expect(b.weeklyIfReceived, 400); // 1200 / 3
    });
  });

  test('a week that started last month only counts this month\'s spending', () {
    final friday = DateTime(2026, 10, 2, 9);
    final b = computeBudget(
      now: friday,
      transactions: [
        tx('income', 3100, DateTime(2026, 10, 1), type: TransactionType.income),
        tx('september-monday', 100, DateTime(2026, 9, 29)),
        tx('october-thursday', 50, DateTime(2026, 10, 1)),
      ],
      receivables: const [],
      personalFixed: const [],
    );
    expect(b.weekSpent, 50);
    expect(b.monthExpenses, 50);
    expect(b.weeksLeft, 5);
    expect(b.weeklyBudget, 570); // (3050 + 50) / 5 - 50
  });

  test('budget can go negative and is rounded to cents', () {
    final b = computeBudget(
      now: now,
      transactions: [
        tx('income', 100, DateTime(2026, 10, 1), type: TransactionType.income),
        tx('big', 1000, DateTime(2026, 10, 14)),
      ],
      receivables: const [],
      personalFixed: const [],
    );
    expect(b.weeklyBudget, closeTo(-1000 + (100 - 1000 + 1000) / 3, 0.005));
    expect(b.weeklyBudget < 0, isTrue);
    expect((b.weeklyBudget * 100).roundToDouble(), b.weeklyBudget * 100);
  });

  test('weeksLeftInMonth counts calendar weeks (Mon..Sun) touching the rest of the month', () {
    expect(weeksLeftInMonth(DateTime(2026, 10, 31, 23)), 1); // Saturday, last day
    expect(weeksLeftInMonth(DateTime(2026, 10, 25)), 2); // Sunday: today + week of 26..31
    expect(weeksLeftInMonth(DateTime(2026, 10, 26)), 1); // Monday of the last week
    expect(weeksLeftInMonth(DateTime(2026, 10, 24)), 2); // Saturday
    expect(weeksLeftInMonth(DateTime(2026, 2, 1)), 5); // Sunday 1st: 1 | 2-8 | 9-15 | 16-22 | 23-28
    expect(weeksLeftInMonth(DateTime(2026, 10, 1)), 5); // Thursday 1st
    expect(weeksLeftInMonth(DateTime(2026, 3, 1)), 6); // Sunday 1st of a 31-day month
  });

  test('on Sunday the rest of the month is not released in one day', () {
    final sunday = DateTime(2026, 10, 25, 10);
    final b = computeBudget(
      now: sunday,
      transactions: [tx('salary', 2000, DateTime(2026, 10, 5), type: TransactionType.income)],
      receivables: const [],
      personalFixed: const [],
    );
    expect(b.weeklyBudget, 1000); // 2000 split over this Sunday's week and the week of 26..31
  });

  test('empty data gives zero budget, never a division error', () {
    final b = computeBudget(now: now, transactions: const [], receivables: const [], personalFixed: const []);
    expect(b.weeklyBudget, 0);
    expect(b.weeklyBudget.isFinite, isTrue);
  });

  group('each money movement counts exactly once', () {
    const rent = FixedExpense(id: 'rent', description: 'Aluguel', amount: 400, scope: 'personal');
    const net = FixedExpense(id: 'net', description: 'Internet', amount: 150, scope: 'personal');

    test('fixed: applied → expense; paid only → expense; neither → pending; applied+paid → once', () {
      final b = computeBudget(
        now: now,
        transactions: [tx(fixedExpenseTransactionId('rent', now), 400, DateTime(2026, 10, 10))],
        receivables: const [],
        personalFixed: const [rent, net],
        paidFixedExpenseIds: const {'rent'},
      );
      expect(b.monthExpenses, 400);
      expect(b.pendingFixed, 150);

      final paidNotApplied = computeBudget(
        now: now,
        transactions: const [],
        receivables: const [],
        personalFixed: const [rent, net],
        paidFixedExpenseIds: const {'net'},
      );
      expect(paidNotApplied.monthExpenses, 150, reason: 'paid money left the account');
      expect(paidNotApplied.pendingFixed, 400);
    });

    test('Studio card mirror is not a household expense (pró-labore already paid for it)', () {
      final b = computeBudget(
        now: now,
        transactions: [
          Transaction(
            id: 'm', description: '[Studio] Esmaltes', amount: 300, type: TransactionType.expense,
            date: DateTime(2026, 10, 13), cardId: 'nu', studioEntryId: 'entry-1',
          ),
        ],
        receivables: const [],
        personalFixed: const [],
        studioMonthProlabore: 1000,
      );
      expect(b.monthExpenses, 0);
      expect(b.monthIncome, 1000);
    });

    test('refund on a card lowers spending instead of inflating income', () {
      final b = computeBudget(
        now: now,
        transactions: [
          tx('salary', 3000, DateTime(2026, 10, 5), type: TransactionType.income),
          Transaction(id: 'buy', description: 'buy', amount: 500, type: TransactionType.expense, date: DateTime(2026, 10, 13), cardId: 'nu'),
          Transaction(id: 'refund', description: 'estorno', amount: 200, type: TransactionType.income, date: DateTime(2026, 10, 13), cardId: 'nu'),
        ],
        receivables: const [],
        personalFixed: const [],
      );
      expect(b.monthIncome, 3000);
      expect(b.monthExpenses, 300);
      expect(b.weekSpent, 300);
    });

    test('a receivable due on the last afternoon of the month still counts', () {
      final b = computeBudget(
        now: now,
        transactions: const [],
        receivables: [rec('late', 800, DateTime(2026, 10, 31, 15))],
        personalFixed: const [],
      );
      expect(b.receivablesDue, 800);
    });

    test('planning a future month does not carry overdue receivables into it', () {
      final b = computeBudget(
        now: DateTime(2026, 12, 15),
        transactions: const [],
        receivables: [rec('old', 500, DateTime(2026, 10, 1)), rec('dec', 100, DateTime(2026, 12, 20))],
        personalFixed: const [],
        includeOverdueReceivables: false,
      );
      expect(b.receivablesDue, 100);
    });
  });

  test('reserve: part of the income is never offered for spending', () {
    final b = computeBudget(
      now: DateTime(2026, 10, 26, 10), // Monday of the last week → 1 week left
      transactions: [tx('salary', 4000, DateTime(2026, 10, 5), type: TransactionType.income)],
      receivables: const [],
      personalFixed: const [],
      reservePercent: 0.15,
    );
    expect(b.reserve, 600);
    expect(b.safeAvailable, 4000);
    expect(b.spendable, 3400);
    expect(b.weeklyBudget, 3400, reason: 'even in the last week, 600 stays untouched');
  });

  test('reserva = % da sobra depois das contas fixas; gastos variáveis não a diminuem', () {
    // Sobra de R$ 1.000 depois das contas → guarda 30% (300) e libera 70% (700) no mês.
    List<Transaction> txs(double spent) => [
          tx('salary', 2500, DateTime(2026, 11, 2), type: TransactionType.income),
          if (spent > 0) tx('mercado', spent, DateTime(2026, 11, 3)),
        ];
    const fixed = [
      FixedExpense(id: 'rent', description: 'Aluguel', amount: 1200, scope: 'personal'),
      FixedExpense(id: 'luz', description: 'Luz', amount: 300, scope: 'personal'),
      FixedExpense(id: 'old', description: 'Cancelado', amount: 999, scope: 'personal', isActive: false),
    ];
    final start = computeBudget(
      now: DateTime(2026, 11, 2, 9), // segunda → 5 semanas tocando novembro
      transactions: txs(0),
      receivables: const [],
      personalFixed: fixed,
      paidFixedExpenseIds: const {'rent'},
      reservePercent: 0.30,
    );
    expect(start.fixedTotal, 1500);
    expect(start.leftoverAfterBills, 1000);
    expect(start.reserve, 300);
    expect(start.spendable, 700);
    expect(start.weeklyBudget, 140, reason: '700 ÷ 5 semanas');

    final afterSpending = computeBudget(
      now: DateTime(2026, 11, 2, 9),
      transactions: txs(200),
      receivables: const [],
      personalFixed: fixed,
      paidFixedExpenseIds: const {'rent'},
      reservePercent: 0.30,
    );
    expect(afterSpending.reserve, 300, reason: 'gastar não diminui o guardado');
    expect(afterSpending.spendable, 500);

    final tight = computeBudget(
      now: DateTime(2026, 11, 2, 9),
      transactions: [tx('salary', 1000, DateTime(2026, 11, 2), type: TransactionType.income)],
      receivables: const [],
      personalFixed: fixed,
      reservePercent: 0.30,
    );
    expect(tight.reserve, 0, reason: 'renda não cobre as contas: nada para guardar');
  });
}
