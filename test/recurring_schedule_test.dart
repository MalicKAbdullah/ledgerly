import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgerly/src/core/data/app_data.dart';
import 'package:ledgerly/src/core/providers.dart';
import 'package:ledgerly/src/features/recurring/models/recurring_template.dart';
import 'package:ledgerly/src/features/recurring/services/recurring_materializer.dart';

import 'helpers/app_harness.dart';
import 'helpers/fakes.dart';

RecurringTemplate _template({
  RecurrenceFrequency frequency = RecurrenceFrequency.monthly,
  int dayOfMonth = 1,
  int intervalMonths = 1,
  DateTime? startDate,
  DateTime? nextRunDate,
  DateTime? settledUntil,
  bool active = true,
}) => RecurringTemplate(
  id: 'rec-1',
  clientId: 'client-1',
  currency: 'USD',
  frequency: frequency,
  dayOfMonth: dayOfMonth,
  intervalMonths: intervalMonths,
  startDate: startDate ?? DateTime(2026, 1, 1),
  nextRunDate: nextRunDate ?? DateTime(2027, 1, 1),
  settledUntil: settledUntil,
  active: active,
  createdAt: DateTime(2026, 1, 1),
);

void main() {
  /// The app's notifier over a vault holding [template], on [today].
  Future<(ProviderContainer, AppHarness)> open(
    RecurringTemplate template,
    DateTime today,
  ) async {
    final app = AppHarness();
    await app.seed(
      AppData(clients: [makeClient()], recurringTemplates: [template]),
    );
    final container = app.container(FakeClock(today));
    addTearDown(container.dispose);
    await container.read(appDataProvider.future);
    return (container, app);
  }

  Future<AppData> saveEdit(
    ProviderContainer container,
    RecurringTemplate Function(RecurringTemplate) edit,
  ) async {
    final notifier = container.read(appDataProvider.notifier);
    final current = container
        .read(appDataProvider)
        .requireValue
        .recurringTemplates
        .single;
    await notifier.saveRecurringTemplate(edit(current));
    return container.read(appDataProvider).requireValue;
  }

  final today = DateTime(2026, 12, 20);

  test('moving the start date past billed months and back bills none of them '
      'again', () async {
    final (container, _) = await open(_template(), today);

    await saveEdit(
      container,
      (t) => t.copyWith(startDate: DateTime(2027, 6, 1)),
    );
    final data = await saveEdit(
      container,
      (t) => t.copyWith(startDate: DateTime(2026, 1, 1)),
    );

    expect(data.invoices, isEmpty);
    expect(data.recurringTemplates.single.nextRunDate, DateTime(2027, 1, 1));
  });

  test('moving the day within a billed month waits for the next one', () async {
    // 20 December is billed.
    final (container, _) = await open(
      _template(dayOfMonth: 20, nextRunDate: DateTime(2027, 1, 20)),
      DateTime(2026, 12, 25),
    );

    final data = await saveEdit(container, (t) => t.copyWith(dayOfMonth: 28));

    expect(data.invoices, isEmpty);
    expect(data.recurringTemplates.single.nextRunDate, DateTime(2027, 1, 28));
  });

  test('a longer interval or a weekly schedule starts after the billed '
      'month', () async {
    for (final (edit, next) in [
      (
        (RecurringTemplate t) => t.copyWith(intervalMonths: 3),
        DateTime(2027, 1, 1),
      ),
      (
        (RecurringTemplate t) =>
            t.copyWith(frequency: RecurrenceFrequency.weekly),
        // The first Thursday (the start date's weekday) of January.
        DateTime(2027, 1, 7),
      ),
    ]) {
      final (container, _) = await open(_template(), today);
      final data = await saveEdit(container, edit);
      expect(data.invoices, isEmpty);
      expect(data.recurringTemplates.single.nextRunDate, next);
    }
  });

  test('a schedule billed on load records what is settled', () async {
    final (container, app) = await open(
      _template(nextRunDate: DateTime(2026, 12, 1)),
      today,
    );

    final data = container.read(appDataProvider).requireValue;
    expect(data.invoices.single.issueDate, DateTime(2026, 12, 1));
    expect(
      (await app.stored()).recurringTemplates.single.settledUntil,
      DateTime(2027, 1, 1),
    );
  });

  test('resuming after more periods than one catch-up run still lands after '
      'today', () async {
    final start = DateTime(2020, 1, 6);
    final (container, _) = await open(
      _template(
        frequency: RecurrenceFrequency.weekly,
        startDate: start,
        nextRunDate: start,
        active: false,
      ),
      today,
    );

    await container
        .read(appDataProvider.notifier)
        .setRecurringActive('rec-1', true);

    final data = container.read(appDataProvider).requireValue;
    expect(data.invoices, isEmpty);
    // Mondays, like the start date.
    expect(data.recurringTemplates.single.nextRunDate, DateTime(2026, 12, 21));
  });

  test('the computed next run matches stepping through the schedule, and '
      'keeps the 31st after short months', () {
    for (final template in [
      _template(dayOfMonth: 31, startDate: DateTime(2026, 1, 31)),
      _template(dayOfMonth: 31, intervalMonths: 5),
      _template(dayOfMonth: 15, startDate: DateTime(2026, 1, 20)),
      _template(frequency: RecurrenceFrequency.weekly),
    ]) {
      var run = RecurringMaterializer.firstRunDate(
        frequency: template.frequency,
        startDate: template.startDate,
        dayOfMonth: template.dayOfMonth,
      );
      for (
        var day = template.startDate;
        day.year < 2029;
        day = DateTime(day.year, day.month, day.day + 1)
      ) {
        while (run.isBefore(day)) {
          run = RecurringMaterializer.advance(template, run);
        }
        expect(
          RecurringMaterializer.firstUnsettledRun(
            template.copyWith(settledUntil: day),
          ),
          run,
          reason: '${template.describeSchedule()} from $day',
        );
      }
    }
  });

  test('a schedule stored without what is settled derives it from its next '
      'run', () {
    DateTime? settled(RecurringTemplate template) {
      final json =
          jsonDecode(jsonEncode(template.toJson())) as Map<String, dynamic>;
      json.remove('settledUntil');
      return RecurringTemplate.fromJson(json).settledUntil;
    }

    expect(
      settled(_template(dayOfMonth: 15, nextRunDate: DateTime(2027, 1, 15))),
      DateTime(2027, 1, 1),
    );
    // Not started yet: nothing is settled.
    expect(settled(_template(nextRunDate: DateTime(2026, 1, 1))), isNull);
  });

  test('a stored schedule without a client is dropped, and the invoices it '
      'made stay', () {
    final stored = AppData(
      recurringTemplates: [_template()],
      invoices: [makeInvoice()],
    );

    final loaded = AppData.fromJson(
      jsonDecode(jsonEncode(stored.toJson())) as Map<String, dynamic>,
    );

    expect(loaded.recurringTemplates, isEmpty);
    expect(loaded.invoices.single.id, 'inv-1');
  });

  test(
    'deleting a client removes their schedules from the running app',
    () async {
      final (container, _) = await open(_template(), today);

      await container.read(appDataProvider.notifier).deleteClient('client-1');

      expect(
        container.read(appDataProvider).requireValue.recurringTemplates,
        isEmpty,
      );
    },
  );
}
