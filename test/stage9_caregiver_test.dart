import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/data.dart';
import 'package:granpal/main.dart';
import 'package:granpal/widgets/molecules/caregiver_menu_row.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _launchCaregiver(
  WidgetTester tester,
  InMemoryGranPalDatabase database,
  DateTime now,
) async {
  await tester.binding.setSurfaceSize(const Size(412, 917));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await database.initialize(referenceTime: now);
  await database.saveSettings(
    const AppSettings(selectedRole: AppRole.caregiver),
  );
  await tester.pumpWidget(GranPalApp(database: database, clock: () => now));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label).hitTestable();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _tab(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(NavigationDestination, label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'person picker and connected people save pending invitations and copy links',
    (tester) async {
      final db = InMemoryGranPalDatabase();
      final clipboard = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard.add(call.arguments['text'] as String);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await _launchCaregiver(tester, db, DateTime.now());
      await _tap(tester, 'Grandpa');
      expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, 'Grandma'))
            .enabled,
        isFalse,
      );
      expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, 'Aunt Eleni'))
            .enabled,
        isFalse,
      );
      expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, 'Grandpa'))
            .selected,
        isTrue,
      );
      await _tap(tester, 'Add a person');
      await _tap(tester, 'Create invitation');
      expect(find.text('Enter a name'), findsOneWidget);
      expect(find.text('Enter a relationship'), findsOneWidget);
      expect(clipboard, isEmpty);

      await tester.enterText(find.byType(TextField).first, ' Sofia ');
      await tester.enterText(find.byType(TextField).last, ' Grandmother ');
      await _tap(tester, 'Create invitation');
      expect(
        find.text(GranPalDemoConstants.invitationLinkCopiedMessage),
        findsOneWidget,
      );
      final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(snackBar.margin, const EdgeInsets.fromLTRB(24, 0, 24, 8));
      expect(
        snackBar.padding,
        const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      );
      final newPerson = (await db.getPeople()).singleWhere(
        (person) => person.name == 'Sofia',
      );
      expect(newPerson.isAvailable, isFalse);
      expect(clipboard.single, newPerson.invitationLink);
      expect((await db.getSettings()).selectedElderId, 'grandpa');
      await tester.fling(find.byType(SnackBar), const Offset(0, 100), 600);
      await tester.pumpAndSettle();
      expect(
        find.text(GranPalDemoConstants.invitationLinkCopiedMessage),
        findsNothing,
      );

      await _tab(tester, 'More');
      expect(
        tester.getSize(find.byType(CaregiverMenuRow).first).height,
        greaterThanOrEqualTo(80),
      );
      await _tap(tester, 'Connected people');
      expect(find.text('Maria · You'), findsOneWidget);
      expect(find.text('Nikos'), findsOneWidget);
      await _tap(tester, 'Invite caregiver');
      await tester.enterText(find.byType(TextField).first, 'Eleni');
      await tester.enterText(find.byType(TextField).last, 'Granddaughter');
      await _tap(tester, 'Create invitation');
      expect(find.text('Granddaughter · Invitation pending'), findsOneWidget);
      expect(
        find.text(GranPalDemoConstants.invitationLinkCopiedMessage),
        findsOneWidget,
      );
      final newCaregiver = (await db.getCaregivers()).singleWhere(
        (person) => person.name == 'Eleni',
      );
      expect(newCaregiver.elderId, 'grandpa');
      expect(newCaregiver.isPendingInvitation, isTrue);
      expect(clipboard.last, newCaregiver.invitationLink);
    },
  );

  testWidgets(
    'dashboard and history open location, event directions and Grandpa’s dialer',
    (tester) async {
      final db = InMemoryGranPalDatabase();
      final now = DateTime.now();
      await db.initialize(referenceTime: now);
      final elder = (await db.getPeople()).singleWhere(
        (person) => person.id == 'grandpa',
      );
      final fall = (await db.getAlerts()).singleWhere(
        (alert) => alert.id == 'alert_today_fall',
      );
      await db.upsertPerson(
        elder.copyWith(
          lastKnownLocation: LocationSnapshot(
            label: 'New shared location',
            latitude: 38,
            longitude: 24,
            updatedAt: now,
          ),
        ),
      );
      const dialerChannel = MethodChannel('granpal/phone');
      const mapsChannel = MethodChannel('granpal/maps');
      final calls = <MethodCall>[];
      final directions = <MethodCall>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(dialerChannel, (call) async {
        calls.add(call);
        return true;
      });
      messenger.setMockMethodCallHandler(mapsChannel, (call) async {
        directions.add(call);
        return true;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(dialerChannel, null);
        messenger.setMockMethodCallHandler(mapsChannel, null);
      });
      await _launchCaregiver(tester, db, now);
      await _tap(tester, 'View location');
      expect(find.text('New shared location'), findsOneWidget);
      await _tap(tester, 'Get directions');
      expect(directions.single.method, 'directions');
      expect(
        Uri.parse(directions.single.arguments as String)
            .queryParameters['destination'],
        '38.0,24.0',
      );

      await _tab(tester, 'Home');
      await _tap(tester, 'View alerts');
      expect(find.text('TODAY'), findsOneWidget);
      expect(find.text('YESTERDAY'), findsOneWidget);
      expect(find.text('False alarm'), findsOneWidget);
      expect(find.text('Evening medication'), findsOneWidget);
      await _tap(tester, 'Grandpa needs help');
      expect(find.text('Emergency alert'), findsOneWidget);
      expect(find.text(fall.location!.label), findsOneWidget);
      await _tap(tester, 'Call Grandpa');
      expect(calls.single.method, 'dial');
      expect(calls.single.arguments, elder.phoneNumber);
      await _tap(tester, 'Get directions');
      expect(
        Uri.parse(directions.last.arguments as String)
            .queryParameters['destination'],
        '${fall.location!.latitude},${fall.location!.longitude}',
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('View alerts'), findsOneWidget);
    },
  );

  testWidgets(
    'settings save explicitly, lock emergencies, and keep drafts local',
    (tester) async {
      final db = InMemoryGranPalDatabase();
      await _launchCaregiver(tester, db, DateTime.now());
      await _tab(tester, 'More');
      await _tap(tester, "Grandpa's settings");
      await _tap(tester, 'Voice prompts');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect((await db.getSettings()).voicePromptsEnabled, isTrue);

      await _tap(tester, "Grandpa's settings");
      await _tap(tester, 'Voice prompts');
      await _tap(tester, 'Vibration');
      await _tap(tester, 'Save changes');
      await _tap(tester, 'Notifications');
      expect(find.text('Always on for safety'), findsNWidgets(2));
      expect(find.byType(SwitchListTile), findsNWidgets(2));
      await _tap(tester, 'Missed medication');
      await _tap(tester, 'Reminder suggestions');
      await _tap(tester, 'Save changes');
      final settings = await db.getSettings();
      expect(settings.voicePromptsEnabled, isFalse);
      expect(settings.vibrationEnabled, isFalse);
      expect(settings.missedMedicationAlertsEnabled, isFalse);
      expect(settings.reminderSuggestionsEnabled, isFalse);
      expect(settings.fallAlertsEnabled, isTrue);
      expect(settings.sosAlertsEnabled, isTrue);
      await _tab(tester, 'Medications');
      expect(find.text('Move Vitamin D to 14:30?'), findsNothing);
    },
  );

  for (final decision in [true, false]) {
    testWidgets(
      'F14 ${decision ? 'accept' : 'keep'} saves the choice without changing today’s dose',
      (tester) async {
        final db = InMemoryGranPalDatabase();
        await _launchCaregiver(tester, db, DateTime(2026, 12, 9, 14, 5));
        await _tab(tester, 'Medications');
        final add = find.widgetWithText(OutlinedButton, 'Add medication');
        await tester.scrollUntilVisible(add, 150);
        await tester.tap(add);
        await tester.pumpAndSettle();
        await _tap(tester, 'Save medication');
        final suggestion = find.text('Move Vitamin D to 14:30?');
        await tester.scrollUntilVisible(suggestion, 100);
        await _tap(tester, 'Move Vitamin D to 14:30?');
        await _tap(tester, decision ? 'Use 14:30' : 'Keep 14:00');
        expect(suggestion, findsNothing);
        final medications = await db.getMedications();
        final vitaminD = medications.singleWhere(
          (medication) => medication.id == 'med_vitamin_d',
        );
        expect(vitaminD.formattedTime, '14:00');
        expect(vitaminD.nextDayScheduledHour, decision ? 14 : null);
        expect(vitaminD.nextDayScheduledMinute, decision ? 30 : null);
        expect(
          vitaminD.suggestionDecision,
          decision
              ? ReminderSuggestionDecision.accepted
              : ReminderSuggestionDecision.keptOriginal,
        );
        expect(
          medications.any((medication) => medication.name == 'Calcium'),
          isTrue,
        );
      },
    );
  }
}
