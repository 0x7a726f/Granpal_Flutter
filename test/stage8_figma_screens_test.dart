import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/data.dart';
import 'package:granpal/main.dart';
import 'package:granpal/screens/elder/elder_home_screen.dart';
import 'package:granpal/theme/theme.dart';
import 'package:granpal/widgets/atoms/granpal_action_button.dart';
import 'package:granpal/widgets/atoms/granpal_status_badge.dart';
import 'package:granpal/widgets/molecules/granpal_info_card.dart';
import 'package:granpal/widgets/molecules/granpal_role_card.dart';
import 'package:granpal/widgets/molecules/medication_dose_card.dart';
import 'package:granpal/widgets/templates/granpal_actions_layout.dart';
import 'package:material_ui/material_ui.dart';

Future<InMemoryGranPalDatabase> _launch(
  WidgetTester tester,
  DateTime now, {
  AppRole? role,
}) async {
  await tester.binding.setSurfaceSize(const Size(412, 917));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final database = InMemoryGranPalDatabase();
  await database.initialize(referenceTime: now);
  if (role != null) {
    await database.saveSettings(AppSettings(selectedRole: role));
  }
  await tester.pumpWidget(GranPalApp(database: database, clock: () => now));
  await tester.pumpAndSettle();
  return database;
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).hitTestable());
  await tester.pumpAndSettle();
}

Medication _vitaminD(List<Medication> medications) =>
    medications.singleWhere((medication) => medication.name == 'Vitamin D');

void main() {
  testWidgets('S0 shows the Figma Role Cards and the speaker button', (
    tester,
  ) async {
    await _launch(tester, DateTime(2026, 12, 9, 10));

    expect(find.text('Welcome!'), findsOneWidget);
    expect(find.text('Who will use GranPal on this phone?'), findsOneWidget);
    expect(find.byType(GranPalRoleCard), findsNWidgets(2));
    expect(
      find.text('Large buttons, SOS, fall checks and medication reminders.'),
      findsOneWidget,
    );
    expect(
      find.text('See their location, manage medication and receive alerts.'),
      findsOneWidget,
    );
    expect(
      tester.getSize(find.byType(GranPalRoleCard).first).height,
      greaterThanOrEqualTo(GranPalRoleCard.minHeight),
    );
    expect(find.text('Tap one option.'), findsOneWidget);
    final speaker = tester.widget<GranPalActionButton>(
      find.widgetWithText(GranPalActionButton, 'Read this screen aloud'),
    );
    expect(speaker.onPressed, isNull, reason: 'Speech comes in Stage 10.');

    await _tap(tester, AppRole.caregiver.label);
    expect(find.text('Welcome!'), findsNothing);
  });

  testWidgets('Role Card fills with the pressed colour while held', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: GranPalTheme.light(),
        home: Scaffold(
          body: GranPalRoleCard(
            icon: Icons.person_outline,
            title: 'I want help and reminders',
            description: 'Large buttons.',
            onTap: () => taps++,
          ),
        ),
      ),
    );
    final ink = tester.widget<InkWell>(find.byType(InkWell));
    expect(ink.highlightColor, GranPalColors.statePressed);
    await tester.tap(find.byType(GranPalRoleCard));
    expect(taps, 1);
  });

  test('E1 greeting follows the time of day', () {
    expect(elderGreeting(DateTime(2026, 12, 9, 7)), 'Good morning!');
    expect(elderGreeting(DateTime(2026, 12, 9, 11, 59)), 'Good morning!');
    expect(elderGreeting(DateTime(2026, 12, 9, 12)), 'Good afternoon!');
    expect(elderGreeting(DateTime(2026, 12, 9, 17, 59)), 'Good afternoon!');
    expect(elderGreeting(DateTime(2026, 12, 9, 18)), 'Good evening!');
  });

  testWidgets('E1 cards and buttons follow Figma', (tester) async {
    await _launch(tester, DateTime(2026, 12, 9, 14, 5), role: AppRole.elder);

    expect(find.text('Good afternoon!'), findsOneWidget);
    final location = tester.widget<GranPalInfoCard>(
      find.widgetWithText(GranPalInfoCard, 'Location sharing is on'),
    );
    expect(location.overline, isNull);
    expect(location.tone, InfoCardTone.success);
    expect(location.subtitle, 'Shared with Maria and Nikos');
    expect(find.text('Vitamin D · 14:00'), findsOneWidget);
    expect(find.text('1 tablet'), findsOneWidget);

    // E1 scrolls as one page, so extra buttons never cover SOS.
    expect(
      tester
          .widget<GranPalActionsLayout>(find.byType(GranPalActionsLayout))
          .fixActions,
      isFalse,
    );
    // Call family and Voice assistant sit at the bottom, below SOS.
    final sos = tester.getRect(find.text('SOS'));
    final call = tester.getRect(find.text('Call family'));
    final voice = tester.getRect(find.text('Voice assistant'));
    expect(call.top, greaterThan(sos.bottom));
    expect(voice.top, greaterThan(call.bottom));
    expect(voice.bottom, greaterThan(917 - 24 - 72 - 1));
  });

  testWidgets('E4 matches Figma when the dose is due', (tester) async {
    await _launch(tester, DateTime(2026, 12, 9, 14, 5), role: AppRole.elder);
    await _tap(tester, 'Open reminder');

    expect(find.text('It’s time for your medication'), findsOneWidget);
    expect(find.text('Take now'), findsOneWidget);
    expect(find.text('1 tablet · 14:00'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    final later = find.widgetWithText(GranPalActionButton, 'Remind me later');
    expect(tester.widget<GranPalActionButton>(later).icon, Icons.schedule);
    final confirm = find.widgetWithText(GranPalActionButton, "I've taken it");
    expect(tester.getRect(later).top, greaterThan(tester.getRect(confirm).top));

    // Android Back still closes the reminder without saving.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Good afternoon!'), findsOneWidget);
  });

  testWidgets('an early dose can be confirmed and is not snoozed', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 9, 13);
    final database = await _launch(tester, now, role: AppRole.elder);
    expect(find.text('Vitamin D · 14:00'), findsOneWidget);
    await _tap(tester, 'Open reminder');

    expect(find.text('Your next medication'), findsOneWidget);
    expect(find.text('Not due yet'), findsOneWidget);
    await _tap(tester, 'Remind me at 14:00');
    var vitaminD = _vitaminD(await database.getMedications());
    expect(vitaminD.todayStatus, MedicationStatus.upcoming);
    expect(vitaminD.snoozedUntil, isNull);

    await _tap(tester, 'Open reminder');
    await _tap(tester, "I've taken it");
    vitaminD = _vitaminD(await database.getMedications());
    expect(vitaminD.todayStatus, MedicationStatus.confirmed);
    final dose = (await database.getDoseConfirmations()).singleWhere(
      (dose) => dose.medicationId == vitaminD.id && dose.recordedAt == now,
    );
    expect(dose.recordedAt, now);
    expect(dose.delayMinutes, -60);
  });

  test('a dose is due at its time or once Pending or Missed', () {
    const medication = Medication(
      id: 'm',
      elderId: 'e',
      name: 'Vitamin D',
      dosage: '1 tablet',
      scheduledHour: 14,
      scheduledMinute: 0,
    );
    expect(medication.isDueAt(DateTime(2026, 12, 9, 13, 59)), isFalse);
    expect(medication.isDueAt(DateTime(2026, 12, 9, 14)), isTrue);
    expect(
      medication
          .copyWith(todayStatus: MedicationStatus.pending)
          .isDueAt(DateTime(2026, 12, 9, 9)),
      isTrue,
    );
    expect(
      medication
          .copyWith(todayStatus: MedicationStatus.missed)
          .isDueAt(DateTime(2026, 12, 9, 9)),
      isTrue,
    );
  });

  testWidgets('C3 cards show dose, frequency and a status badge', (
    tester,
  ) async {
    await _launch(
      tester,
      DateTime(2026, 12, 9, 14, 5),
      role: AppRole.caregiver,
    );
    await _tap(tester, 'Medications');

    final card = find.widgetWithText(MedicationDoseCard, 'Vitamin D');
    expect(
      find.descendant(of: card, matching: find.text('1 tablet · Daily')),
      findsOneWidget,
    );
    final badge = tester.widget<GranPalStatusBadge>(
      find.descendant(of: card, matching: find.byType(GranPalStatusBadge)),
    );
    expect(badge.label, 'Pending · waiting for Grandpa');
    expect(badge.tone, StatusBadgeTone.warning);
  });

  group('Actions layout', () {
    Future<void> pumpLayout(
      WidgetTester tester,
      Size size,
      double scale,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: GranPalTheme.light(),
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(scale),
            ),
            child: Scaffold(
              body: GranPalActionsLayout(
                content: [for (var i = 0; i < 12; i++) Text('Line $i')],
                actions: const [Text('Bottom action')],
              ),
            ),
          ),
        ),
      );
    }

    // Is the action inside the scrolling part?
    bool scrollsWithContent(WidgetTester tester) => find
        .ancestor(
          of: find.text('Bottom action'),
          matching: find.byType(CustomScrollView),
        )
        .evaluate()
        .isNotEmpty;

    testWidgets('buttons stay fixed on a tall phone at normal text', (
      tester,
    ) async {
      await pumpLayout(tester, const Size(412, 917), 1);
      expect(scrollsWithContent(tester), isFalse);
      expect(
        tester.getBottomLeft(find.text('Bottom action')).dy,
        closeTo(917 - GranPalSpacing.space24, 1),
      );
    });

    testWidgets('buttons scroll with the content at 200 % text', (
      tester,
    ) async {
      await pumpLayout(tester, const Size(412, 917), 2);
      expect(scrollsWithContent(tester), isTrue);
    });

    testWidgets('buttons scroll with the content on a short screen', (
      tester,
    ) async {
      await pumpLayout(tester, const Size(800, 500), 1);
      expect(scrollsWithContent(tester), isTrue);
    });
  });
}
