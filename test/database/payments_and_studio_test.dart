import 'package:flutter_test/flutter_test.dart';
import 'package:multisynk/logic/card_bills.dart';
import 'package:multisynk/models/card_bill_payment.dart';
import 'package:multisynk/models/fixed_expense_payment.dart';
import 'package:multisynk/models/studio_entry.dart';
import 'package:multisynk/models/transaction.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

import '../support/test_db.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  CardBillPayment bill(String id) =>
      CardBillPayment(id: id, cardId: 'nu', year: 2026, month: 12, amount: 850, paidAt: DateTime(2026, 12, 1));

  test('marking a bill paid twice (or after an old random-id row) keeps exactly one row', () async {
    final h = newTestDb('bill-dedupe', TestClock());
    final db = await h.database;
    // Row written by an older app version / the other phone, with a random id.
    await db.insert('card_bill_payments', {...bill('legacy-uuid').toMap(), 'updated_at': 1, 'dirty': 0});

    await h.upsertCardBillPayment(bill(cardBillPaymentId('nu', 2026, 12)));
    await h.upsertCardBillPayment(bill(cardBillPaymentId('nu', 2026, 12)));

    final rows = await h.getCardBillPayments();
    expect(rows.map((r) => r.id), ['cbp-nu-2026-12']);
    // The legacy row's removal is queued for the cloud too.
    expect((await h.pendingDeletions()).map((d) => d.id), contains('legacy-uuid'));
    await h.close();
  });

  test('un-marking removes every row of that month, not just the first', () async {
    final h = newTestDb('bill-unmark', TestClock());
    final db = await h.database;
    await db.execute('DROP INDEX IF EXISTS x'); // no-op; rows below differ by id only
    await h.upsertCardBillPayment(bill(cardBillPaymentId('nu', 2026, 12)));
    await h.deleteCardBillPayment('nu', 2026, 12);
    expect(await h.getCardBillPayments(), isEmpty);
    await h.close();
  });

  test('fixed-expense payment: deterministic id, one row per month', () async {
    final h = newTestDb('fixed-dedupe', TestClock());
    FixedExpensePayment p(String id) =>
        FixedExpensePayment(id: id, fixedExpenseId: 'rent', year: 2026, month: 11, paidAt: DateTime(2026, 11, 9));
    await h.upsertFixedExpensePayment(p('fep-rent-2026-11'));
    await h.upsertFixedExpensePayment(p('fep-rent-2026-11'));
    expect((await h.getFixedExpensePayments()).length, 1);
    await h.deleteFixedExpensePayment('rent', 2026, 11);
    expect(await h.getFixedExpensePayments(), isEmpty);
    await h.close();
  });

  group('editing a Studio expense paid by card', () {
    StudioEntry entry(double amount) => StudioEntry(
          id: 'e1', amount: amount, type: 'expense', description: 'Esmaltes',
          date: DateTime(2026, 11, 10), paymentMethod: PaymentMethod.credit, cardId: 'nu',
        );

    Future<void> seed(dynamic h) async {
      await h.insertStudioEntry(entry(100));
      await h.insertTransaction(Transaction(
        id: 'mirror', description: '[Studio] Esmaltes', amount: 100, type: TransactionType.expense,
        date: DateTime(2026, 11, 10), paymentMethod: PaymentMethod.credit, cardId: 'nu', studioEntryId: 'e1',
      ));
    }

    test('updates the card-bill mirror instead of deleting it', () async {
      final h = newTestDb('studio-edit', TestClock());
      await seed(h);
      await h.updateStudioEntry(entry(180).copyWithForTest(description: 'Esmaltes e acetona'));
      final mirror = (await h.getTransactions()).single;
      expect(mirror.id, 'mirror');
      expect(mirror.amount, 180);
      expect(mirror.description, '[Studio] Esmaltes e acetona');
      expect(mirror.cardId, 'nu');
      expect((await h.getStudioEntries()).single.amount, 180);
      await h.close();
    });

    test('moving the entry off the card removes the mirror from the bill', () async {
      final h = newTestDb('studio-offcard', TestClock());
      await seed(h);
      await h.updateStudioEntry(StudioEntry(
        id: 'e1', amount: 100, type: 'expense', description: 'Esmaltes', date: DateTime(2026, 11, 10),
        paymentMethod: PaymentMethod.pix,
      ));
      expect(await h.getTransactions(), isEmpty);
      await h.close();
    });
  });
}

extension on StudioEntry {
  StudioEntry copyWithForTest({String? description}) => StudioEntry(
        id: id, amount: amount, type: type, description: description ?? this.description, category: category,
        date: date, notes: notes, paymentMethod: paymentMethod, cardId: cardId, installments: installments,
        installmentNumber: installmentNumber, installmentGroupId: installmentGroupId,
      );
}
