import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/data.dart';
import 'package:granpal/main.dart';
import 'package:granpal/screens/caregiver/caregiver_alerts_screen.dart';
import 'package:granpal/screens/caregiver/caregiver_home_screen.dart';
import 'package:granpal/theme/theme.dart';
import 'package:granpal/widgets/molecules/granpal_map_card.dart';
import 'package:granpal/widgets/molecules/granpal_menu_row.dart';
import 'package:granpal/widgets/molecules/granpal_selection_option.dart';
import 'package:granpal/widgets/molecules/granpal_toggle_row.dart';
import 'package:granpal/widgets/molecules/medication_dose_card.dart';
import 'package:material_ui/material_ui.dart';

import 'support/settings_switches.dart';

Future<void> _launchCaregiver(
  WidgetTester tester,
  InMemoryGranPalDatabase database,
  DateTime now, {
  String selectedElderId = GranPalDemoConstants.defaultElderId,
}) async {
  await tester.binding.setSurfaceSize(const Size(412, 917));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await database.initialize(referenceTime: now);
  await database.saveSettings(
    AppSettings(
      selectedRole: AppRole.caregiver,
      selectedElderId: selectedElderId,
    ),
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

Future<void> _expectOnlySwitchToggles(
  WidgetTester tester,
  String title,
  String subtitle,
) async {
  final row = find.widgetWithText(GranPalToggleRow, title);
  bool value() => tester.widget<Switch>(settingsSwitch(title)).value;
  final initial = value();
  for (final point in [
    tester.getCenter(find.text(title)),
    tester.getCenter(find.text(subtitle)),
    tester.getTopLeft(row) + const Offset(8, 8),
  ]) {
    await tester.tapAt(point);
    await tester.pumpAndSettle();
    expect(
      value(),
      initial,
      reason: '$title should ignore taps outside its switch',
    );
  }
  await tapSettingsSwitch(tester, title);
  expect(value(), !initial);
}

// A fixed Wednesday 13:00, like Figma's demo day (Morning confirmed, the
// 12:31 fall, Vitamin D next). The real clock would change C10 by the time
// of day: after 15:00 a missed Vitamin D adds its own alert.
final _wednesday = DateTime(2026, 12, 9, 13);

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
      await _launchCaregiver(tester, db, _wednesday);
      await _tap(tester, 'Grandpa');
      // C1a: only Grandpa can be chosen; the others are shown faded.
      for (final label in [
        'Grandma · Unavailable',
        'Aunt Eleni · Unavailable',
      ]) {
        final option = find.widgetWithText(GranPalSelectionOption, label);
        expect(tester.widget<GranPalSelectionOption>(option).onTap, isNull);
        expect(
          find.ancestor(of: option, matching: find.byType(Opacity)),
          findsOneWidget,
        );
      }
      expect(
        tester
            .widget<GranPalSelectionOption>(
              find.widgetWithText(GranPalSelectionOption, 'Grandpa'),
            )
            .selected,
        isTrue,
      );
      await _tap(tester, 'Add a person');
      expect(
        find.text('Connect another older adult you look after.'),
        findsOneWidget,
      );
      expect(find.text('Their relationship to you'), findsOneWidget);
      expect(find.text('Share an invitation'), findsOneWidget);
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
        tester.getSize(find.byType(GranPalMenuRow).first).height,
        GranPalMenuRow.height,
      );
      await _tap(tester, 'Connected people');
      expect(find.text('People connected to Grandpa.'), findsOneWidget);
      expect(find.text('Sharing care with Maria and Nikos'), findsOneWidget);
      expect(find.text('Maria · You'), findsOneWidget);
      expect(find.text('Nikos'), findsOneWidget);
      await _tap(tester, 'Invite caregiver');
      expect(find.text('Relationship to Grandpa'), findsOneWidget);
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
      final now = _wednesday;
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
      // C1 shows a Small Map Card; tapping it opens the Location tab (C2)
      // with a Large map the caregiver can move (F6).
      GranPalMapCard mapCard() => tester.widget<GranPalMapCard>(
        find.byType(GranPalMapCard).hitTestable(),
      );
      expect(
        (mapCard().size, mapCard().interactive),
        (MapCardSize.small, false),
      );
      await _tap(tester, 'New shared location');
      expect(find.text('Grandpa’s location'), findsOneWidget);
      expect(
        (mapCard().size, mapCard().interactive),
        (MapCardSize.large, true),
      );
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
      expect(find.text('Grandpa’s alerts'), findsOneWidget);
      expect(find.text('Falls, SOS and missed doses.'), findsOneWidget);
      expect(find.text('TODAY'), findsOneWidget);
      expect(find.text('YESTERDAY'), findsOneWidget);
      expect(find.text('False alarm'), findsOneWidget);
      expect(find.text('Evening medication'), findsOneWidget);
      await _tap(tester, 'Grandpa needs help');
      expect(find.text('Emergency alert'), findsOneWidget);
      expect(find.text('Possible fall · no response'), findsOneWidget);
      expect(
        find.text('No answer to the safety check within 20 seconds.'),
        findsOneWidget,
      );
      expect(find.text(fall.location!.label), findsOneWidget);
      expect(
        tester.widget<GranPalMapCard>(find.byType(GranPalMapCard).last).size,
        MapCardSize.medium,
      );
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
    'only switches toggle settings, with explicit saving and locked emergencies',
    (tester) async {
      final db = InMemoryGranPalDatabase();
      await _launchCaregiver(tester, db, _wednesday);
      await _tab(tester, 'More');
      await _tap(tester, 'Grandpa’s settings');
      expect(
        find.text('Adjust the experience on Grandpa’s phone.'),
        findsOneWidget,
      );
      await tapSettingsSwitch(tester, 'Voice prompts');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect((await db.getSettings()).voicePromptsEnabled, isTrue);

      await _tap(tester, 'Grandpa’s settings');
      await _expectOnlySwitchToggles(
        tester,
        'Voice prompts',
        'Read reminders aloud',
      );
      await _expectOnlySwitchToggles(
        tester,
        'Vibration',
        'Vibrate with reminders',
      );
      await _tap(tester, 'Save changes');
      await _tap(tester, 'Notifications');
      expect(find.text('Always on for safety'), findsNWidgets(2));
      // Fall and SOS show a disabled Switch that stays on.
      final switches = tester.widgetList<Switch>(find.byType(Switch)).toList();
      expect(switches, hasLength(4));
      expect(switches.take(2).map((s) => (s.value, s.onChanged)), [
        (true, null),
        (true, null),
      ]);
      for (final title in ['Fall alerts', 'SOS and help requests']) {
        await tapSettingsSwitch(tester, title);
        expect(tester.widget<Switch>(settingsSwitch(title)).value, isTrue);
      }
      await _expectOnlySwitchToggles(
        tester,
        'Missed medication',
        'A dose is not confirmed',
      );
      await _expectOnlySwitchToggles(
        tester,
        'Reminder suggestions',
        'A new reminder time is suggested',
      );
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

  for (final elderName in ['Grandma', 'Aunt Eleni']) {
    testWidgets('More and settings use the selected elder name ($elderName)', (
      tester,
    ) async {
      final db = InMemoryGranPalDatabase();
      await db.initialize(referenceTime: _wednesday);
      final elder = (await db.getPeople()).singleWhere(
        (person) => person.name == elderName,
      );
      await db.upsertPerson(elder.copyWith(isAvailable: true));
      await _launchCaregiver(tester, db, _wednesday, selectedElderId: elder.id);

      await _tab(tester, 'More');
      expect(find.text('Grandpa’s settings'), findsNothing);
      await _tap(tester, '$elderName’s settings');
      expect(find.text('$elderName’s settings'), findsNWidgets(2));
      expect(
        find.text('Adjust the experience on $elderName’s phone.'),
        findsOneWidget,
      );

      await tester.pageBack();
      await tester.pumpAndSettle();
      await _tap(tester, 'Notifications');
      expect(
        find.text('Choose the alerts you receive about $elderName.'),
        findsOneWidget,
      );
    });
  }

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
        // Add medication stays at the bottom, so the page may need scrolling.
        await tester.ensureVisible(find.text('Move Vitamin D to 14:30?'));
        await tester.pumpAndSettle();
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

  group('Stage 9 review fixes', () {
    final now = DateTime(2026, 12, 10, 14, 5);

    testWidgets('C1 follows Figma and reads times from the app clock', (
      tester,
    ) async {
      final db = InMemoryGranPalDatabase();
      await db.initialize(referenceTime: now);
      final elder = (await db.getPeople()).singleWhere(
        (person) => person.id == 'grandpa',
      );
      await db.upsertPerson(
        elder.copyWith(
          lastKnownLocation: LocationSnapshot(
            label: 'Near Syntagma, Athens',
            latitude: 37.97,
            longitude: 23.73,
            updatedAt: now.subtract(const Duration(minutes: 5)),
          ),
        ),
      );
      await _launchCaregiver(tester, db, now);

      expect(find.text('Care dashboard'), findsOneWidget);
      expect(find.text('Latest location'), findsOneWidget);
      // B4: "5 min ago" uses the app clock, not the phone's clock.
      expect(find.text('Connected · Updated 5 min ago'), findsOneWidget);
      expect(find.text('Updated 5 min ago'), findsOneWidget);
      expect(find.text('View location'), findsNothing);
      // View alerts and Call Grandpa never wrap their labels. The test font
      // is wider than Inter, so at 412 dp they stack here...
      double lineHeight(String label) =>
          tester.getSize(find.text(label)).height;
      expect(lineHeight('Call Grandpa'), lineHeight('View alerts'));
      expect(lineHeight('Call Grandpa'), lessThanOrEqualTo(24));
      // ...and with room to spare they sit side by side, as in Figma.
      await tester.binding.setSurfaceSize(const Size(700, 917));
      await tester.pumpAndSettle();
      final alerts = tester.getRect(find.text('View alerts'));
      final call = tester.getRect(find.text('Call Grandpa'));
      expect(alerts.center.dy, closeTo(call.center.dy, 1));
      expect(alerts.left, lessThan(call.left));
      await tester.binding.setSurfaceSize(const Size(412, 917));
      await tester.pumpAndSettle();

      await _tab(tester, 'More');
      expect(find.text('More'), findsWidgets);
      expect(find.text('Invite caregivers'), findsOneWidget);
      expect(find.text('Voice and vibration'), findsOneWidget);
      expect(find.text('Choose which alerts you get'), findsOneWidget);
    });

    testWidgets('C5 shows the Figma banner and follows a cancel live', (
      tester,
    ) async {
      final db = InMemoryGranPalDatabase();
      final repository = GranPalRepository(db, clock: () => now);
      await repository.initialize();
      final sos = await repository.triggerSos(
        initialStatus: DeliveryStatus.delivered,
      );
      await _launchCaregiver(tester, db, now);

      expect(find.text('SOS alert'), findsOneWidget);
      await _tap(tester, 'Grandpa needs help');
      expect(find.text('Held the SOS button for 2 seconds.'), findsOneWidget);
      expect(find.text(sos.formattedTime), findsOneWidget);
      expect(find.text('Last known location'), findsOneWidget);
      FilledButton callButton() => tester.widget<FilledButton>(
        find.ancestor(
          of: find.text('Call Grandpa'),
          matching: find.byWidgetPredicate((w) => w is FilledButton),
        ),
      );
      final red = callButton().style!.backgroundColor!.resolve({});
      expect(red, GranPalColors.emergency);
    });

    for (final withAlert in [false, true]) {
      testWidgets(
        'C2 keeps Get directions on screen${withAlert ? ' under an alert banner' : ''}',
        (tester) async {
          final db = InMemoryGranPalDatabase();
          if (withAlert) {
            final repository = GranPalRepository(db, clock: () => now);
            await repository.initialize();
            await repository.triggerSos(
              initialStatus: DeliveryStatus.delivered,
            );
          }
          await _launchCaregiver(tester, db, now);
          await _tab(tester, 'Location');

          expect(find.text('SOS alert'), withAlert ? findsOne : findsNothing);
          final card = tester.widget<GranPalMapCard>(
            find.byType(GranPalMapCard).hitTestable(),
          );
          expect((card.size, card.fitHeight), (MapCardSize.large, true));
          final mapHeight = tester
              .getSize(
                find
                    .descendant(
                      of: find.byType(GranPalMapCard).hitTestable(),
                      matching: find.byType(ClipRRect),
                    )
                    .first,
              )
              .height;
          // Without a banner the map has Figma's 464 dp. Under the banner it
          // gives up height so the button is still above the tab bar.
          expect(mapHeight, withAlert ? inInclusiveRange(152, 463) : 464);
          expect(find.text('Get directions').hitTestable(), findsOneWidget);
          expect(
            tester.getRect(find.text('Get directions')).bottom,
            lessThan(tester.getRect(find.byType(NavigationBar)).top),
          );
        },
      );
    }

    testWidgets('C2 with large text scrolls past a Medium map', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final db = InMemoryGranPalDatabase();
      await _launchCaregiver(tester, db, now);
      await _tab(tester, 'Location');

      final card = tester.widget<GranPalMapCard>(
        find.byType(GranPalMapCard).hitTestable(),
      );
      expect((card.size, card.fitHeight), (MapCardSize.medium, false));
      // Dragging on the heading (not on the map) scrolls the page.
      await tester.dragFrom(
        tester.getCenter(find.text('Grandpa’s location')),
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();
      expect(find.text('Get directions').hitTestable(), findsOneWidget);
    });

    testWidgets('the keyboard does not close itself on the invite form', (
      tester,
    ) async {
      final db = InMemoryGranPalDatabase();
      await _launchCaregiver(tester, db, now);
      await _tab(tester, 'More');
      await _tap(tester, 'Connected people');
      await _tap(tester, 'Invite caregiver');

      await tester.tap(find.byType(TextField).first);
      await tester.pump();
      EditableText nameField() =>
          tester.widget<EditableText>(find.byType(EditableText).first);
      expect(nameField().focusNode.hasFocus, isTrue);

      // The keyboard takes 300 dp, leaving less than 600 dp for the page.
      tester.view.viewInsets = FakeViewPadding(
        bottom: 300 * tester.view.devicePixelRatio,
      );
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      // Before the fix the layout switched, the form was rebuilt and the
      // field lost focus, so Android closed the keyboard again.
      expect(nameField().focusNode.hasFocus, isTrue);
      expect(find.text('Create invitation').hitTestable(), findsOneWidget);

      tester.testTextInput.enterText('Eleni');
      await tester.pump();
      expect(find.text('Eleni'), findsOneWidget);
    });

    test('compact Action Buttons use 16 dp before the icon', () {
      EdgeInsetsGeometry? paddingOf(bool compact) =>
          GranPalButtonStyles.actionButton(
            ActionButtonStyle.primary,
            compact: compact,
          ).padding!.resolve({});
      expect(paddingOf(false), GranPalButtonStyles.padding);
      expect(
        paddingOf(true),
        const EdgeInsetsDirectional.fromSTEB(16, 8, 24, 8),
      );
    });

    test('a cancelled fall stays a fall in C10 (B1)', () async {
      final repository = GranPalRepository(
        InMemoryGranPalDatabase(),
        clock: () => now,
      );
      await repository.initialize();
      final fall = await repository.triggerSos(
        type: AlertType.possibleFallNoResponse,
      );
      await repository.cancelActiveSos();
      final cancelled = repository.activeElderAlerts.singleWhere(
        (alert) => alert.id == fall.id,
      );
      expect(cancelled.type, AlertType.fallCancelled);
      expect(cancelled.historyHeader, endsWith('· Possible fall cancelled'));
      expect(cancelled.title, 'False alarm');

      final sos = await repository.triggerSos();
      await repository.cancelActiveSos();
      expect(
        repository.activeElderAlerts
            .singleWhere((alert) => alert.id == sos.id)
            .type,
        AlertType.sosCancelled,
      );
    });

    test('Alert Banner texts match the three Figma variants', () async {
      final repository = GranPalRepository(
        InMemoryGranPalDatabase(),
        clock: () => now,
      );
      await repository.initialize();
      final expected = {
        AlertType.possibleFallNoResponse: (
          'Possible fall · no response',
          'No answer to the safety check within 20 seconds.',
        ),
        AlertType.sosSent: ('SOS alert', 'Held the SOS button for 2 seconds.'),
        AlertType.helpRequested: (
          'Possible fall · asked for help',
          'Answered “I need help” after a possible fall.',
        ),
      };
      for (final MapEntry(key: type, value: (label, detail))
          in expected.entries) {
        final alert = await repository.triggerSos(type: type);
        expect((alert.type.bannerLabel, alert.detailText), (label, detail));
        await repository.cancelActiveSos();
      }
    });

    testWidgets(
      'C5 updates live to False alarm and green call button after cancel',
      (tester) async {
        final repository = GranPalRepository(
          InMemoryGranPalDatabase(),
          clock: () => now,
        );
        await repository.initialize();
        final sos = await repository.triggerSos(
          initialStatus: DeliveryStatus.delivered,
        );
        await tester.binding.setSurfaceSize(const Size(412, 917));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp(
            theme: GranPalTheme.light(),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () =>
                        Navigator.of(context)
                            .push(caregiverEmergencyRoute(repository, sos.id)),
                    child: const Text('Open C5'),
                  ),
                ),
              ),
            ),
          ),
        );
        await _tap(tester, 'Open C5');

        FilledButton callButton() => tester.widget<FilledButton>(
          find.ancestor(
            of: find.text('Call Grandpa'),
            matching: find.byWidgetPredicate((w) => w is FilledButton),
          ),
        );
        expect(find.text('SOS alert'), findsOneWidget);
        expect(
          callButton().style!.backgroundColor!.resolve({}),
          GranPalColors.emergency,
        );

        await repository.cancelActiveSos();
        await tester.pumpAndSettle();

        expect(find.text('False alarm'), findsOneWidget);
        expect(find.text('Grandpa said he was fine'), findsOneWidget);
        expect(
          callButton().style!.backgroundColor!.resolve({}),
          GranPalColors.actionPrimary,
        );
      },
    );

    testWidgets(
      'Updated ago refreshes each minute across C1, C2 and C5, and respects lifecycle',
      (tester) async {
        // Just after the 12:31 demo fall, whose place was read at 12:29.
        var current = DateTime(2026, 12, 10, 12, 33);
        final db = InMemoryGranPalDatabase();
        await tester.binding.setSurfaceSize(const Size(412, 917));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await db.initialize(referenceTime: current);
        await db.saveSettings(
          const AppSettings(selectedRole: AppRole.caregiver),
        );
        await tester.pumpWidget(GranPalApp(database: db, clock: () => current));
        await tester.pumpAndSettle();

        // C1 starts at 2 min ago, then updates automatically after 1 minute.
        expect(find.text('Connected · Updated 2 min ago'), findsOneWidget);
        expect(find.text('Updated 2 min ago'), findsOneWidget);
        current = current.add(const Duration(minutes: 1));
        await tester.pump(const Duration(minutes: 1));
        expect(find.text('Connected · Updated 3 min ago'), findsOneWidget);
        expect(find.text('Updated 3 min ago'), findsOneWidget);

        // C2 Location tab updates automatically while open.
        await _tab(tester, 'Location');
        expect(find.text('Updated 3 min ago'), findsOneWidget);
        current = current.add(const Duration(minutes: 1));
        await tester.pump(const Duration(minutes: 1));
        expect(find.text('Updated 4 min ago'), findsOneWidget);

        // C5 Emergency alert updates automatically while open. It shows the
        // place saved with the fall (12:29), not Grandpa's live one (M4).
        await _tab(tester, 'Home');
        await _tap(tester, 'View alerts');
        await _tap(tester, 'Grandpa needs help');
        expect(find.text('Updated 6 min ago'), findsOneWidget);
        current = current.add(const Duration(minutes: 1));
        await tester.pump(const Duration(minutes: 1));
        expect(find.text('Updated 7 min ago'), findsOneWidget);

        // Pausing stops background ticks; resuming refreshes right away.
        for (final state in const [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        current = current.add(const Duration(minutes: 3));
        await tester.pump(const Duration(minutes: 3));
        expect(find.text('Updated 7 min ago'), findsOneWidget);

        for (final state in const [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await tester.pump();
        expect(find.text('Updated 10 min ago'), findsOneWidget);
      },
    );

    testWidgets(
      'shared clock timer turns an Upcoming dose Pending at its due minute on C3',
      (tester) async {
        var current = DateTime(2026, 12, 10, 19, 59);
        final db = InMemoryGranPalDatabase();
        await tester.binding.setSurfaceSize(const Size(412, 917));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await db.initialize(referenceTime: current);
        await db.saveSettings(
          const AppSettings(selectedRole: AppRole.caregiver),
        );
        await tester.pumpWidget(GranPalApp(database: db, clock: () => current));
        await tester.pumpAndSettle();

        await _tab(tester, 'Medications');
        final eveningCard = find.widgetWithText(
          MedicationDoseCard,
          'Evening medication',
        );
        await tester.scrollUntilVisible(eveningCard, 150);
        expect(
          find.descendant(of: eveningCard, matching: find.text('Upcoming')),
          findsOneWidget,
        );

        current = DateTime(2026, 12, 10, 20, 0);
        await tester.pump(const Duration(minutes: 1));
        expect(
          find.descendant(
            of: eveningCard,
            matching: find.text('Pending · waiting for Grandpa'),
          ),
          findsOneWidget,
        );
      },
    );
  });

  testWidgets('the C2 map is built only once Location is opened, then kept', (
    tester,
  ) async {
    final db = InMemoryGranPalDatabase();
    await _launchCaregiver(tester, db, DateTime(2026, 12, 10, 14, 5));
    final maps = find.byType(GranPalMapCard, skipOffstage: false);
    // Home: only C1's small map. The hidden Location tab has no map yet, so
    // it downloads no tiles before anyone looks at it.
    expect(maps, findsOneWidget);
    expect(find.text('Grandpa’s location', skipOffstage: false), findsNothing);

    await _tab(tester, 'Location');
    expect(maps, findsNWidgets(2));
    final c2 = tester.state(maps.last);

    // Back on Home the C2 map stays built, so its pan and zoom are kept.
    await _tab(tester, 'Home');
    expect(maps, findsNWidgets(2));
    await _tab(tester, 'Location');
    expect(identical(tester.state(maps.last), c2), isTrue);
  });

  testWidgets(
    'C2 preserves GranPalMapCard state when an alert banner toggles fit layout',
    (tester) async {
      final now = DateTime(2026, 12, 10, 14, 5);
      final repository = GranPalRepository(
        InMemoryGranPalDatabase(),
        clock: () => now,
      );
      addTearDown(repository.dispose);
      await repository.initialize();
      await repository.selectRole(AppRole.caregiver);

      // 670 dp height: 670 - 65 (app bar) - 80 (nav bar) = 525 dp >= 504
      // without a banner (fit == true), and drops below 504 dp once the
      // emergency alert banner appears (fit == false).
      await tester.binding.setSurfaceSize(const Size(412, 670));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: GranPalTheme.light(),
          home: ListenableBuilder(
            listenable: repository,
            builder: (context, _) => CaregiverHomeScreen(
              repository: repository,
              onOpenDemoControls: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _tab(tester, 'Location');
      final mapFinder = find.byType(GranPalMapCard).hitTestable();
      expect(tester.widget<GranPalMapCard>(mapFinder).fitHeight, isTrue);
      final stateBefore = tester.state(mapFinder);

      // Emergency banner shrinks the Location tab below locationFitMinHeight.
      await repository.triggerSos(initialStatus: DeliveryStatus.delivered);
      await tester.pumpAndSettle();
      expect(find.text('SOS alert'), findsOneWidget);
      expect(tester.widget<GranPalMapCard>(mapFinder).fitHeight, isFalse);
      expect(identical(tester.state(mapFinder), stateBefore), isTrue);

      // Cancelling the emergency restores the fitted layout, still same state.
      await repository.cancelActiveSos();
      await tester.pumpAndSettle();
      expect(tester.widget<GranPalMapCard>(mapFinder).fitHeight, isTrue);
      expect(identical(tester.state(mapFinder), stateBefore), isTrue);
    },
  );
}
