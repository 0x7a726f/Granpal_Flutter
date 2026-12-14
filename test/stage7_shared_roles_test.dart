import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/data.dart';
import 'package:granpal/main.dart';
import 'package:granpal/theme/theme.dart';
import 'package:granpal/widgets/atoms/granpal_action_button.dart';
import 'package:granpal/widgets/molecules/medication_dose_card.dart';
import 'package:material_ui/material_ui.dart';

Future<void> tapText(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

Future<void> chooseDemoAction(WidgetTester tester, String action) async {
  await tester.longPress(find.text('GranPal'));
  await tester.pumpAndSettle();
  await tapText(tester, action);
}

void main() {
  testWidgets('the elder snoozes and confirms the caregiver’s saved dose', (
    tester,
  ) async {
    final db = InMemoryGranPalDatabase();
    final now = DateTime(2026, 12, 9, 13);
    await tester.binding.setSurfaceSize(const Size(412, 917));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(GranPalApp(database: db, clock: () => now));
    await tester.pumpAndSettle();
    await tapText(tester, AppRole.caregiver.label);
    await tapText(tester, 'Medications');

    final add = find.widgetWithText(OutlinedButton, 'Add medication');
    await tester.scrollUntilVisible(add, 150);
    await tester.tap(add);
    await tester.pumpAndSettle();
    await tapText(tester, 'Save medication');
    final calcium = (await db.getMedications()).singleWhere(
      (medication) => medication.name == 'Calcium',
    );
    await tapText(tester, 'Home');
    await chooseDemoAction(tester, 'Switch role (keep data)');
    await tapText(tester, AppRole.elder.label);

    expect(
      find.textContaining(RegExp(r'^Good (morning|afternoon|evening)!$')),
      findsOneWidget,
    );
    expect(find.text('Location sharing is on'), findsOneWidget);
    await chooseDemoAction(tester, 'Trigger medication reminder');
    await tapText(tester, 'Calcium');
    expect(find.text('It’s time for your medication'), findsOneWidget);
    expect(find.text('Take now'), findsOneWidget);
    expect(find.text('1 tablet · ${calcium.formattedTime}'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    final confirm = find.widgetWithText(GranPalActionButton, 'I’ve taken it');
    expect(
      tester.getSize(confirm).height,
      greaterThanOrEqualTo(GranPalSizes.buttonLarge),
    );

    await tapText(tester, 'Remind me later');
    expect(
      find.textContaining(RegExp(r'^Good (morning|afternoon|evening)!$')),
      findsOneWidget,
    );
    final snoozed = (await db.getMedications()).singleWhere(
      (medication) => medication.id == calcium.id,
    );
    expect(snoozed.snoozedUntil, now.add(const Duration(minutes: 15)));
    expect(snoozed.todayConfirmedAt, isNull);
    expect(
      (await db.getDoseConfirmations()).where(
        (dose) => dose.medicationId == calcium.id,
      ),
      isEmpty,
    );

    await chooseDemoAction(tester, 'Trigger medication reminder');
    await tapText(tester, 'Calcium');
    await tapText(tester, 'I’ve taken it');
    expect(
      find.textContaining(RegExp(r'^Good (morning|afternoon|evening)!$')),
      findsOneWidget,
    );
    await chooseDemoAction(tester, 'Switch role (keep data)');
    await tapText(tester, AppRole.caregiver.label);
    await tapText(tester, 'Medications');

    final card = find.widgetWithText(MedicationDoseCard, 'Calcium');
    expect(
      find.descendant(of: card, matching: find.text('Confirmed')),
      findsOneWidget,
    );
    final confirmed = tester.widget<MedicationDoseCard>(card).medication;
    expect(confirmed.todayConfirmedAt, now);
    expect(confirmed.snoozedUntil, isNull);
    final history = (await db.getDoseConfirmations()).where(
      (dose) => dose.medicationId == calcium.id,
    );
    expect(history.single.recordedAt, now);
  });

  testWidgets(
    'a foreground reminder stays usable after the calendar day rolls over',
    (tester) async {
      var now = DateTime(2026, 12, 9, 23, 59, 50);
      final db = InMemoryGranPalDatabase();
      await db.initialize(referenceTime: now);
      await db.saveSettings(const AppSettings(selectedRole: AppRole.elder));
      await tester.pumpWidget(GranPalApp(database: db, clock: () => now));
      await tester.pumpAndSettle();
      await tapText(tester, 'Open reminder');
      expect(find.text('Vitamin D'), findsOneWidget);

      now = DateTime(2026, 12, 10);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      final morning = (await db.getMedications()).first;
      expect(morning.todayStatus, MedicationStatus.upcoming);
      expect(morning.todayConfirmedAt, isNull);

      await tapText(tester, 'I’ve taken it');
      final history = await db.getDoseConfirmations();
      expect(history.first.medicationId, 'med_vitamin_d');
      expect(history.first.recordedAt, now);
    },
  );

  testWidgets(
    'fall and caregiver triggers use shared data and reset asks first',
    (tester) async {
      final db = InMemoryGranPalDatabase();
      await tester.pumpWidget(GranPalApp(database: db));
      await tester.pumpAndSettle();
      await tapText(tester, AppRole.elder.label);
      await chooseDemoAction(tester, 'Trigger fall');
      expect(find.text('Are you okay?'), findsOneWidget);
      await tapText(tester, 'I need help');
      expect(find.text('SOS sent'), findsOneWidget);
      // E5 has no Back arrow (Figma); Android Back returns to E1.
      expect(find.byType(BackButton), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await chooseDemoAction(tester, 'Switch role (keep data)');
      await tapText(tester, AppRole.caregiver.label);
      expect(find.text('Grandpa asked for help'), findsOneWidget);
      expect(
        (await db.getAlerts()).where(
          (alert) => alert.type == AlertType.helpRequested,
        ),
        hasLength(1),
      );
      // One emergency at a time: the demo alert reuses the open one.
      final alertCount = (await db.getAlerts()).length;
      await chooseDemoAction(tester, 'Trigger caregiver alert');
      expect(find.text('Emergency SOS sent by Grandpa'), findsNothing);
      expect((await db.getAlerts()).length, alertCount);
      expect(
        (await db.getAlerts()).where((alert) => alert.isActive),
        hasLength(1),
      );

      await chooseDemoAction(tester, 'Reset demo data');
      await tapText(tester, 'Cancel');
      expect((await db.getAlerts()).length, alertCount);

      await chooseDemoAction(tester, 'Reset demo data');
      await tapText(tester, 'Reset');
      expect(find.text('Welcome!'), findsOneWidget);
      expect((await db.getAlerts()).any((alert) => alert.isActive), isFalse);
      expect((await db.getMedications()).length, 3);
    },
  );
}
