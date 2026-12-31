import 'package:flutter_test/flutter_test.dart';
import 'package:ledgerly/src/core/data/app_data.dart';
import 'package:ledgerly/src/features/backup/services/backup_service.dart';
import 'package:ledgerly/src/features/estimates/models/estimate.dart';
import 'package:ledgerly/src/features/expenses/models/expense.dart';
import 'package:ledgerly/src/features/recurring/models/recurring_template.dart';

import 'helpers/fakes.dart';

RecurringTemplate _schedule(DateTime nextRunDate) => RecurringTemplate(
  id: 'rec-1',
  clientId: 'client-1',
  currency: 'USD',
  frequency: RecurrenceFrequency.monthly,
  startDate: DateTime(2026, 1, 1),
  nextRunDate: nextRunDate,
  createdAt: DateTime(2026, 1, 1),
);

Estimate _estimate(EstimateStatus status) => Estimate(
  id: 'est-1',
  number: 'EST-2026-0001',
  clientId: 'client-1',
  currency: 'USD',
  issueDate: DateTime(2026, 1, 1),
  validUntil: DateTime(2026, 2, 1),
  status: status,
  createdAt: DateTime(2026, 1, 1),
  acceptedAt: status == EstimateStatus.accepted ? DateTime(2026, 1, 9) : null,
);

Expense _expense(String id) => Expense(
  id: id,
  date: DateTime(2026, 1, 1),
  category: ExpenseCategory.other,
  description: id,
  amountMinor: 100,
  currency: 'USD',
  createdAt: DateTime(2026, 1, 1),
);

void main() {
  test('merging never rewinds a recurring schedule, so billed months are not '
      'billed again', () {
    final ahead = AppData(
      recurringTemplates: [_schedule(DateTime(2026, 9, 1))],
    );
    final behind = AppData(
      recurringTemplates: [_schedule(DateTime(2026, 6, 1))],
    );

    for (final (mine, theirs) in [(ahead, behind), (behind, ahead)]) {
      expect(
        BackupService.merge(mine, theirs).recurringTemplates.single.nextRunDate,
        DateTime(2026, 9, 1),
      );
    }
  });

  test('merging keeps an accepted estimate over its earlier draft', () {
    final draft = AppData(estimates: [_estimate(EstimateStatus.draft)]);
    final accepted = AppData(estimates: [_estimate(EstimateStatus.accepted)]);

    for (final (mine, theirs) in [(draft, accepted), (accepted, draft)]) {
      expect(
        BackupService.merge(mine, theirs).estimates.single.status,
        EstimateStatus.accepted,
      );
    }
  });

  test('merging keeps the expenses of both sides without duplicates', () {
    final merged = BackupService.merge(
      AppData(expenses: [_expense('a'), _expense('b')]),
      AppData(expenses: [_expense('b'), _expense('c')]),
    );

    expect(merged.expenses.map((e) => e.id), ['a', 'b', 'c']);
  });

  test('merging keeps this device\'s numbers and renumbers incoming '
      'documents that collide', () {
    final year = DateTime(2026, 6, 1);
    final mine = AppData(
      invoices: [makeInvoice(id: 'mine', issueDate: year)],
      estimates: [_estimate(EstimateStatus.draft)],
    );
    final theirs = AppData(
      invoices: [
        makeInvoice(id: 'theirs', issueDate: year),
        makeInvoice(id: 'other', number: 'INV-2026-0002', issueDate: year),
      ],
      estimates: [
        Estimate(
          id: 'est-2',
          number: 'EST-2026-0001',
          clientId: 'client-1',
          currency: 'USD',
          issueDate: year,
          validUntil: year,
          createdAt: year,
          convertedInvoiceId: 'theirs',
          convertedInvoiceNumber: 'INV-2026-0001',
        ),
      ],
    );

    final merged = BackupService.merge(mine, theirs);

    expect(
      {for (final i in merged.invoices) i.id: i.number},
      {
        'mine': 'INV-2026-0001',
        'theirs': 'INV-2026-0003',
        'other': 'INV-2026-0002',
      },
    );
    final incoming = merged.estimates.last;
    expect(incoming.number, 'EST-2026-0002');
    expect(incoming.convertedInvoiceNumber, 'INV-2026-0003');

    // Importing the same backup again changes no number.
    expect(BackupService.merge(merged, theirs).toJson(), merged.toJson());
  });
}
