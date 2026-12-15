import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/data.dart';
import 'package:granpal/main.dart';
import 'package:granpal/widgets/molecules/medication_dose_card.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).hitTestable());
  await tester.pumpAndSettle();
}

Future<void> _tab(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(NavigationDestination, label));
  await tester.pumpAndSettle();
}

Future<void> _chooseDemoAction(WidgetTester tester, String label) async {
  await tester.longPress(find.text('GranPal'));
  await tester.pumpAndSettle();
  await _tap(tester, label);
}

void main() {
  group('Missed doses repository rules (Stage 10A)', () {
    test('60-minute missed rule saves one alert when C9 switch is on and snooze does not delay it', () async {
      var now = DateTime(2026, 12, 10, 14, 50);
      final repo = GranPalRepository(
        InMemoryGranPalDatabase(),
        clock: () => now,
      );
      addTearDown(repo.dispose);
      await repo.initialize();

      // Snooze at 14:50 until 15:05 — must not delay the 15:00 missed deadline.
      await repo.snoozeMedication('med_vitamin_d');
      expect(
        repo.activeMedications
            .singleWhere((m) => m.id == 'med_vitamin_d')
            .todayStatus,
        MedicationStatus.pending,
      );

      // At 14:59: still pending, no new missed-medication alert yet.
      now = DateTime(2026, 12, 10, 14, 59);
      expect(await repo.refreshForClock(), isEmpty);
      expect(
        repo.activeMedications
            .singleWhere((m) => m.id == 'med_vitamin_d')
            .todayStatus,
        MedicationStatus.pending,
      );

      // At 15:00 (60 min past 14:00): turns missed and saves one C10 alert.
      now = DateTime(2026, 12, 10, 15, 0);
      final created = await repo.refreshForClock();
      expect(created, hasLength(1));
      expect(created.single.type, AlertType.missedMedication);
      expect(created.single.title, 'Vitamin D');
      expect(created.single.subtitle, 'Not confirmed by Grandpa');
      expect(created.single.timestamp, DateTime(2026, 12, 10, 15, 0));
      expect(
        repo.activeMedications
            .singleWhere((m) => m.id == 'med_vitamin_d')
            .todayStatus,
        MedicationStatus.missed,
      );

      // A later tick does not create a duplicate alert.
      now = DateTime(2026, 12, 10, 15, 1);
      expect(await repo.refreshForClock(), isEmpty);
      expect(
        repo.activeElderAlerts.where(
          (alert) =>
              alert.type == AlertType.missedMedication &&
              alert.title == 'Vitamin D',
        ),
        hasLength(1),
      );
    });

    test('C9 Missed medication switch off updates the card without saving a C10 alert', () async {
      var now = DateTime(2026, 12, 10, 14, 30);
      final repo = GranPalRepository(
        InMemoryGranPalDatabase(),
        clock: () => now,
      );
      addTearDown(repo.dispose);
      await repo.initialize();
      await repo.updateNotificationSettings(
        missedMedicationAlertsEnabled: false,
      );
      final beforeAlerts = repo.activeElderAlerts.length;

      now = DateTime(2026, 12, 10, 15, 0);
      final created = await repo.refreshForClock();
      expect(created, isEmpty);
      expect(
        repo.activeMedications
            .singleWhere((m) => m.id == 'med_vitamin_d')
            .todayStatus,
        MedicationStatus.missed,
      );
      expect(repo.activeElderAlerts, hasLength(beforeAlerts));
    });

    test('late confirmation turns a missed dose Confirmed while keeping the C10 alert', () async {
      var now = DateTime(2026, 12, 10, 14, 30);
      final repo = GranPalRepository(
        InMemoryGranPalDatabase(),
        clock: () => now,
      );
      addTearDown(repo.dispose);
      await repo.initialize();

      now = DateTime(2026, 12, 10, 15, 0);
      final created = await repo.refreshForClock();
      expect(created, hasLength(1));

      // Grandpa confirms late at 15:20.
      now = DateTime(2026, 12, 10, 15, 20);
      await repo.confirmDose('med_vitamin_d');

      final vitaminD = repo.activeMedications.singleWhere(
        (m) => m.id == 'med_vitamin_d',
      );
      expect(vitaminD.todayStatus, MedicationStatus.confirmed);
      expect(vitaminD.todayConfirmedAt, now);
      expect(
        repo.activeElderAlerts.any((alert) => alert.id == created.single.id),
        isTrue,
      );

      // Next day: because it was confirmed late, midnight does not save a
      // duplicate missed history entry for 10 Dec Vitamin D.
      now = DateTime(2026, 12, 11, 8, 30);
      await repo.refreshForNewDay();
      final dec10VitaminD = repo.doseConfirmations.where(
        (dose) => dose.id == 'conf_med_vitamin_d_20261210',
      );
      expect(dec10VitaminD.single.wasMissed, isFalse);
    });

    test('reopening the app after 60 minutes immediately marks overdue dose missed and logs C10 alert', () async {
      final db = InMemoryGranPalDatabase();
      // First session at 14:30 saves Vitamin D as pending.
      final first = GranPalRepository(
        db,
        clock: () => DateTime(2026, 12, 10, 14, 30),
      );
      await first.initialize();
      first.dispose();

      // Reopen at 15:30 (90 min past 14:00) without waiting for a clock tick.
      final reopened = GranPalRepository(
        db,
        clock: () => DateTime(2026, 12, 10, 15, 30),
      );
      addTearDown(reopened.dispose);
      await reopened.initialize();

      final vitaminD = reopened.activeMedications.singleWhere(
        (m) => m.id == 'med_vitamin_d',
      );
      expect(vitaminD.todayStatus, MedicationStatus.missed);
      expect(
        reopened.activeElderAlerts.where(
          (alert) =>
              alert.id == 'alert_missed_med_vitamin_d_20261210' &&
              alert.type == AlertType.missedMedication,
        ),
        hasLength(1),
      );
    });
  });

  group('Missed doses on the first open of a new day (review fix)', () {
    test('opening after several days, past a dose time + 60 min, logs a C10 alert for each late dose', () async {
      final db = InMemoryGranPalDatabase();
      // Last used on Friday 11 Dec in the evening.
      final first = GranPalRepository(
        db,
        clock: () => DateTime(2026, 12, 11, 21, 0),
      );
      await first.initialize();
      first.dispose();

      // Next opened on Tuesday 15 Dec at 15:30: 08:00 and 14:00 are over
      // 60 minutes late, 20:00 is still to come.
      final reopened = GranPalRepository(
        db,
        clock: () => DateTime(2026, 12, 15, 15, 30),
      );
      addTearDown(reopened.dispose);
      await reopened.initialize();

      MedicationStatus status(String id) =>
          reopened.activeMedications.singleWhere((m) => m.id == id).todayStatus;
      expect(status('med_morning'), MedicationStatus.missed);
      expect(status('med_vitamin_d'), MedicationStatus.missed);
      expect(status('med_evening'), MedicationStatus.upcoming);

      final missedAlertIds = reopened.activeElderAlerts
          .where((alert) => alert.type == AlertType.missedMedication)
          .map((alert) => alert.id)
          .toSet();
      expect(
        missedAlertIds,
        containsAll(<String>[
          'alert_missed_med_morning_20261215',
          'alert_missed_med_vitamin_d_20261215',
        ]),
      );
      expect(
        missedAlertIds.contains('alert_missed_med_evening_20261215'),
        isFalse,
      );

      // Opening again the same day does not add the alerts twice.
      final again = GranPalRepository(
        db,
        clock: () => DateTime(2026, 12, 15, 15, 45),
      );
      addTearDown(again.dispose);
      await again.initialize();
      expect(
        again.activeElderAlerts
            .where((alert) => alert.type == AlertType.missedMedication)
            .length,
        reopened.activeElderAlerts
            .where((alert) => alert.type == AlertType.missedMedication)
            .length,
      );
    });

    test('with the C9 "Missed medication" switch off, the dose is still Missed but no alert is made', () async {
      final db = InMemoryGranPalDatabase();
      final first = GranPalRepository(
        db,
        clock: () => DateTime(2026, 12, 11, 21, 0),
      );
      await first.initialize();
      await first.updateNotificationSettings(
        missedMedicationAlertsEnabled: false,
      );
      first.dispose();

      final reopened = GranPalRepository(
        db,
        clock: () => DateTime(2026, 12, 15, 10, 0),
      );
      addTearDown(reopened.dispose);
      await reopened.initialize();

      expect(
        reopened.activeMedications
            .singleWhere((m) => m.id == 'med_morning')
            .todayStatus,
        MedicationStatus.missed,
      );
      expect(
        reopened.activeElderAlerts.any(
          (alert) => alert.id == 'alert_missed_med_morning_20261215',
        ),
        isFalse,
      );
    });
  });

  group('Missed doses UI and Demo Controls (Stage 10A)', () {
    testWidgets(
      'crossing 60 minutes while C3 is open flips the card to Missed and records a C10 alert',
      (tester) async {
        var now = DateTime(2026, 12, 10, 14, 59);
        final db = InMemoryGranPalDatabase();
        await tester.binding.setSurfaceSize(const Size(412, 917));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await db.initialize(referenceTime: now);
        await db.saveSettings(
          const AppSettings(selectedRole: AppRole.caregiver),
        );
        await tester.pumpWidget(GranPalApp(database: db, clock: () => now));
        await tester.pumpAndSettle();

        await _tab(tester, 'Medications');
        final vitaminDCard = find.widgetWithText(
          MedicationDoseCard,
          'Vitamin D',
        );
        expect(
          find.descendant(
            of: vitaminDCard,
            matching: find.text('Pending · waiting for Grandpa'),
          ),
          findsOneWidget,
        );

        now = DateTime(2026, 12, 10, 15, 0);
        await tester.pump(const Duration(minutes: 1));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: vitaminDCard,
            matching: find.text('Not confirmed by Grandpa'),
          ),
          findsOneWidget,
        );

        await _tab(tester, 'Home');
        await _tap(tester, 'View alerts');
        expect(find.text('15:00 · Missed medication'), findsOneWidget);
        expect(find.text('Vitamin D'), findsOneWidget);
      },
    );

    testWidgets(
      'Demo Controls Miss the next dose updates C1/C3/C10 and survives late confirmation',
      (tester) async {
        final now = DateTime(2026, 12, 10, 14, 5);
        final db = InMemoryGranPalDatabase();
        await tester.binding.setSurfaceSize(const Size(412, 917));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await db.initialize(referenceTime: now);
        await db.saveSettings(
          const AppSettings(selectedRole: AppRole.caregiver),
        );
        await tester.pumpWidget(GranPalApp(database: db, clock: () => now));
        await tester.pumpAndSettle();

        // Trigger missed dose via Demo Controls without waiting 60 minutes.
        await _chooseDemoAction(tester, 'Miss the next dose');
        expect(find.text('Not confirmed by Grandpa'), findsOneWidget);

        await _tap(tester, 'View alerts');
        expect(find.text('14:05 · Missed medication'), findsOneWidget);
        expect(find.text('Vitamin D'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Switch to Grandpa, confirm Vitamin D late, then switch back to Maria.
        await _chooseDemoAction(tester, 'Switch role (keep data)');
        await _tap(tester, AppRole.elder.label);
        await _tap(tester, 'Open reminder');
        await _tap(tester, 'I’ve taken it');

        await _chooseDemoAction(tester, 'Switch role (keep data)');
        await _tap(tester, AppRole.caregiver.label);
        await _tab(tester, 'Medications');
        final vitaminDCard = find.widgetWithText(
          MedicationDoseCard,
          'Vitamin D',
        );
        expect(
          find.descendant(of: vitaminDCard, matching: find.text('Confirmed')),
          findsOneWidget,
        );

        // The missed-medication alert stays in C10 history.
        await _tab(tester, 'Home');
        await _tap(tester, 'View alerts');
        expect(find.text('14:05 · Missed medication'), findsOneWidget);
        expect(find.text('Vitamin D'), findsOneWidget);
      },
    );

    testWidgets(
      'Demo Controls Miss the next dose creates no C10 alert when C9 switch is off',
      (tester) async {
        final now = DateTime(2026, 12, 10, 14, 5);
        final db = InMemoryGranPalDatabase();
        await tester.binding.setSurfaceSize(const Size(412, 917));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await db.initialize(referenceTime: now);
        await db.saveSettings(
          const AppSettings(
            selectedRole: AppRole.caregiver,
            missedMedicationAlertsEnabled: false,
          ),
        );
        await tester.pumpWidget(GranPalApp(database: db, clock: () => now));
        await tester.pumpAndSettle();

        await _chooseDemoAction(tester, 'Miss the next dose');
        expect(find.text('Not confirmed by Grandpa'), findsOneWidget);

        await _tap(tester, 'View alerts');
        expect(find.text('14:05 · Missed medication'), findsNothing);
      },
    );
  });
}
