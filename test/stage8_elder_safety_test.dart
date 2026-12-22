import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/data.dart';
import 'package:granpal/main.dart';
import 'package:granpal/theme/theme.dart';
import 'package:granpal/widgets/atoms/granpal_action_button.dart';
import 'package:granpal/widgets/atoms/sos_hold_button.dart';
import 'package:granpal/widgets/molecules/granpal_countdown.dart';
import 'package:granpal/widgets/organisms/granpal_action_dialog.dart';
import 'package:material_ui/material_ui.dart';

final _now = DateTime(2026, 12, 9, 14, 5);

Future<InMemoryGranPalDatabase> _launchAsElder(
  WidgetTester tester, {
  InMemoryGranPalDatabase? storage,
}) async {
  await tester.binding.setSurfaceSize(const Size(412, 917));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final database = storage ?? InMemoryGranPalDatabase();
  await database.initialize(referenceTime: _now);
  await database.saveSettings(const AppSettings(selectedRole: AppRole.elder));
  await tester.pumpWidget(GranPalApp(database: database, clock: () => _now));
  await tester.pumpAndSettle();
  return database;
}

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label).hitTestable();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _triggerFall(WidgetTester tester) async {
  await tester.longPress(find.text('GranPal'));
  await tester.pumpAndSettle();
  await _tap(tester, 'Trigger fall');
  expect(find.text('Are you okay?'), findsOneWidget);
}

Future<void> _holdSos(WidgetTester tester) async {
  final sos = find.byType(SosHoldButton);
  await tester.ensureVisible(sos);
  await tester.pumpAndSettle();
  final hold = await tester.startGesture(tester.getCenter(sos));
  await tester.pump(GranPalDemoConstants.sosHoldDuration);
  await hold.up();
  await tester.pumpAndSettle();
  expect(find.text('Help is on the way'), findsOneWidget);
}

/// These tests have no microphone, so the bar offers the touch reply.
Future<void> _openListeningBar(WidgetTester tester) async {
  expect(find.text('Listening…'), findsNothing);
  await tester.ensureVisible(find.text('Tap to choose a reply'));
  await tester.pumpAndSettle();
  await _tap(tester, 'Tap to choose a reply');
}

Future<AlertEvent> _activeAlert(InMemoryGranPalDatabase database) async =>
    (await database.getAlerts()).singleWhere((alert) => alert.isActive);

final _voiceDialog = find.byWidgetPredicate(
  (widget) => widget is GranPalVoiceReplyDialog,
);

class _DelayedDeliveryDatabase extends InMemoryGranPalDatabase {
  final allowDeliveryWrite = Completer<void>();
  bool deliveryWriteStarted = false;

  @override
  Future<void> upsertAlert(AlertEvent alert) async {
    if (alert.isActive &&
        alert.deliveries.any(
          (receipt) => receipt.status == DeliveryStatus.delivered,
        )) {
      deliveryWriteStarted = true;
      await allowDeliveryWrite.future;
    }
    await super.upsertAlert(alert);
  }
}

/// Fails like a database that stays busy, until [failing] is `false`.
class _FailingDatabase extends InMemoryGranPalDatabase {
  bool failing = false;

  @override
  Future<void> initialize({DateTime? referenceTime}) async {
    if (failing) throw Exception('database is locked');
    await super.initialize(referenceTime: referenceTime);
  }

  @override
  Future<void> upsertAlert(AlertEvent alert) async {
    if (failing) throw Exception('database is locked');
    await super.upsertAlert(alert);
  }
}

void main() {
  testWidgets('a start-up that fails shows a message and can be repeated', (
    tester,
  ) async {
    final database = _FailingDatabase()..failing = true;
    await tester.pumpWidget(GranPalApp(database: database));
    await tester.pumpAndSettle();
    expect(find.text('Could not open GranPal.'), findsOneWidget);

    await _tap(tester, 'Try again');
    expect(find.text('Could not open GranPal.'), findsOneWidget);

    database.failing = false;
    await _tap(tester, 'Try again');
    expect(find.text('Could not open GranPal.'), findsNothing);
    expect(find.text('I want help and reminders'), findsOneWidget);
  });

  testWidgets('an SOS or a cancellation that is not saved says so', (
    tester,
  ) async {
    final database = _FailingDatabase();
    await _launchAsElder(tester, storage: database);
    final sos = find.byType(SosHoldButton);
    await tester.ensureVisible(sos);
    await tester.pumpAndSettle();
    database.failing = true;
    final hold = await tester.startGesture(tester.getCenter(sos));
    await tester.pump(GranPalDemoConstants.sosHoldDuration);
    await hold.up();
    await tester.pumpAndSettle();
    expect(find.text('Could not send the alert. Try again.'), findsOneWidget);
    expect(find.text('Help is on the way'), findsNothing);
    await _tap(tester, 'Close');

    database.failing = false;
    await _holdSos(tester);

    database.failing = true;
    await _tap(tester, 'Cancel – I’m fine');
    await _tap(tester, 'Yes, I’m fine');
    expect(find.text('Could not cancel the alert. Try again.'), findsOneWidget);

    database.failing = false;
    await _tap(tester, 'Cancel – I’m fine');
    await _tap(tester, 'Yes, I’m fine');
    expect(find.text('Help is on the way'), findsNothing);
    expect(
      (await database.getAlerts()).where((alert) => alert.isActive),
      isEmpty,
    );
  });

  testWidgets('a short tap, early release and moving away leave SOS idle', (
    tester,
  ) async {
    final database = await _launchAsElder(tester);
    final sos = find.byType(SosHoldButton);
    await tester.ensureVisible(sos);
    await tester.pumpAndSettle();

    await tester.tap(sos);
    await tester.pump(const Duration(seconds: 2));
    final early = await tester.startGesture(tester.getCenter(sos));
    await tester.pump(const Duration(milliseconds: 1900));
    await early.up();
    await tester.pump(const Duration(seconds: 1));

    final moved = await tester.startGesture(tester.getCenter(sos));
    await tester.pump(const Duration(milliseconds: 800));
    await moved.moveBy(const Offset(150, 0));
    await tester.pump(const Duration(seconds: 2));
    await moved.up();
    await tester.pumpAndSettle();

    expect(
      find.textContaining(RegExp(r'^Good (morning|afternoon|evening)!$')),
      findsOneWidget,
    );
    expect(find.text('SOS sent'), findsNothing);
    expect(
      (await database.getAlerts()).where((alert) => alert.isActive),
      isEmpty,
    );
  });

  testWidgets(
    'held SOS progresses, offers simulated 112, and cancels its alert',
    (tester) async {
      final database = await _launchAsElder(tester);
      final sos = find.byType(SosHoldButton);
      await tester.ensureVisible(sos);
      await tester.pumpAndSettle();
      final hold = await tester.startGesture(tester.getCenter(sos));
      await tester.pump(const Duration(milliseconds: 1999));
      expect(find.text('SOS sent'), findsNothing);
      await tester.pump(const Duration(milliseconds: 1));
      await hold.up();
      await tester.pumpAndSettle();

      expect(find.text('SOS sent'), findsOneWidget);
      expect(find.text('Near Syntagma, Athens'), findsOneWidget);
      final started = await _activeAlert(database);
      expect(started.type, AlertType.sosSent);
      expect(started.deliveries.map((receipt) => receipt.status), [
        DeliveryStatus.sending,
        DeliveryStatus.sending,
      ]);

      // Figma Contact Row prototype: 1 s to Delivered. Seen is not
      // simulated: it waits for Maria to open the alert in her role.
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Delivered'), findsNWidgets(2));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Delivered'), findsNWidgets(2));
      expect(find.text('Seen'), findsNothing);
      final delivered = await _activeAlert(database);
      expect(delivered.id, started.id);
      expect(
        delivered.deliveries.every(
          (receipt) => receipt.status == DeliveryStatus.delivered,
        ),
        isTrue,
      );

      await _tap(tester, 'Call 112 (simulation)');
      expect(find.text('Call simulation'), findsOneWidget);
      expect(find.text('Calling 112'), findsOneWidget);
      expect(find.text('Simulated call'), findsOneWidget);
      await _tap(tester, 'End call');
      expect(find.text('SOS sent'), findsOneWidget);

      await _tap(tester, 'Cancel – I’m fine');
      expect(find.text('Cancel the alert?'), findsOneWidget);
      expect(
        find.text('We will tell Maria and Nikos that you are fine.'),
        findsOneWidget,
      );
      await _tap(tester, 'No, keep the alert');
      expect((await _activeAlert(database)).id, started.id);
      await _tap(tester, 'Cancel – I’m fine');
      await _tap(tester, 'Yes, I’m fine');
      await tester.pump(const Duration(seconds: 5));

      expect(
        find.textContaining(RegExp(r'^Good (morning|afternoon|evening)!$')),
        findsOneWidget,
      );
      final alerts = await database.getAlerts();
      expect(alerts.where((alert) => alert.isActive), isEmpty);
      final cancelled = alerts.singleWhere((alert) => alert.id == started.id);
      expect(cancelled.type, AlertType.sosCancelled);
      expect(cancelled.title, 'False alarm');
    },
  );

  testWidgets('fall voice reply can mark the elder okay before timeout', (
    tester,
  ) async {
    final database = await _launchAsElder(tester);
    await _triggerFall(tester);
    await _openListeningBar(tester);
    expect(_voiceDialog, findsOneWidget);
    expect(find.text('Voice response'), findsOneWidget);
    expect(find.text('Choose your reply.'), findsOneWidget);
    expect(
      find.descendant(of: _voiceDialog, matching: find.text('Help')),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(of: _voiceDialog, matching: find.text('I’m OK')),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 20));

    expect(
      find.textContaining(RegExp(r'^Good (morning|afternoon|evening)!$')),
      findsOneWidget,
    );
    final alerts = await database.getAlerts();
    expect(alerts.where((alert) => alert.isActive), isEmpty);
    expect(
      alerts.any(
        (alert) =>
            alert.type == AlertType.possibleFallOk && alert.timestamp == _now,
      ),
      isTrue,
    );
  });

  testWidgets(
    'fall timeout dismisses voice reply and persists one active alert',
    (tester) async {
      final database = await _launchAsElder(tester);
      await _triggerFall(tester);
      await _openListeningBar(tester);
      expect(_voiceDialog, findsOneWidget);
      await tester.pump(const Duration(seconds: 18));
      expect(find.text('SOS sent'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(find.text('SOS sent'), findsOneWidget);
      expect(_voiceDialog, findsNothing);
      expect(find.text('Help is on the way'), findsOneWidget);
      final alert = await _activeAlert(database);
      expect(alert.type, AlertType.possibleFallNoResponse);
      expect(alert.location?.label, 'Near Syntagma, Athens');
      expect(alert.deliveries, hasLength(2));
    },
  );

  testWidgets('medication voice choices use the same confirmation handler', (
    tester,
  ) async {
    final database = await _launchAsElder(tester);
    await _tap(tester, 'Open reminder');
    await _openListeningBar(tester);
    expect(
      find.descendant(of: _voiceDialog, matching: find.text('Later')),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(of: _voiceDialog, matching: find.text('I’ve taken it')),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining(RegExp(r'^Good (morning|afternoon|evening)!$')),
      findsOneWidget,
    );
    final medication = (await database.getMedications()).singleWhere(
      (item) => item.id == 'med_vitamin_d',
    );
    expect(medication.todayStatus, MedicationStatus.confirmed);
    expect(medication.todayConfirmedAt, _now);
  });

  testWidgets('cancelling waits for an in-flight delivery write', (
    tester,
  ) async {
    final database = _DelayedDeliveryDatabase();
    await _launchAsElder(tester, storage: database);
    await _triggerFall(tester);
    await _tap(tester, 'I need help');
    final started = await _activeAlert(database);

    await tester.pump(const Duration(seconds: 1));
    expect(database.deliveryWriteStarted, isTrue);
    await _tap(tester, 'Cancel – I’m fine');
    await _tap(tester, 'Yes, I’m fine');
    expect(find.text('SOS sent'), findsOneWidget);

    database.allowDeliveryWrite.complete();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));
    final cancelled = (await database.getAlerts()).singleWhere(
      (alert) => alert.id == started.id,
    );
    // It started as a fall ("I need help"), so C10 still calls it a fall.
    expect(cancelled.type, AlertType.fallCancelled);
    expect(cancelled.isActive, isFalse);
    expect(
      find.textContaining(RegExp(r'^Good (morning|afternoon|evening)!$')),
      findsOneWidget,
    );
  });

  testWidgets('a fall during an active SOS reuses the open alert', (
    tester,
  ) async {
    final database = await _launchAsElder(tester);
    await _holdSos(tester);
    final first = await _activeAlert(database);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('View active SOS'), findsOneWidget);

    await _triggerFall(tester);
    await _tap(tester, 'I need help');
    expect((await _activeAlert(database)).id, first.id);

    await _tap(tester, 'Cancel – I’m fine');
    await _tap(tester, 'Yes, I’m fine');
    expect(
      find.textContaining(RegExp(r'^Good (morning|afternoon|evening)!$')),
      findsOneWidget,
    );
    expect(find.text('View active SOS'), findsNothing);
    expect(
      (await database.getAlerts()).where((alert) => alert.isActive),
      isEmpty,
    );
  });

  testWidgets('receipts keep advancing after Android Back leaves E5', (
    tester,
  ) async {
    final database = await _launchAsElder(tester);
    await _holdSos(tester);
    expect(find.byType(BackButton), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
      find.textContaining(RegExp(r'^Good (morning|afternoon|evening)!$')),
      findsOneWidget,
    );

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    final alert = await _activeAlert(database);
    expect(
      alert.deliveries.every(
        (receipt) => receipt.status == DeliveryStatus.delivered,
      ),
      isTrue,
    );
    await tester.ensureVisible(find.text('View active SOS'));
    await tester.pumpAndSettle();
    await _tap(tester, 'View active SOS');
    expect(find.text('Delivered'), findsNWidgets(2));
  });

  testWidgets('Maria’s receipt turns Seen only when she opens the alert', (
    tester,
  ) async {
    final database = await _launchAsElder(tester);
    await _holdSos(tester);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Delivered'), findsNWidgets(2));

    // On the one demo phone: back to E1, then switch to Maria's role.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.longPress(find.text('GranPal'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Switch role (keep data)');
    await _tap(tester, AppRole.caregiver.label);
    expect(find.text('Care dashboard'), findsOneWidget);
    // The alert card alone is not Seen: Maria has not opened it yet.
    expect(
      (await _activeAlert(database)).deliveries
          .map((receipt) => receipt.status),
      everyElement(DeliveryStatus.delivered),
    );

    await _tap(tester, 'Grandpa needs help');
    expect(find.text('Emergency alert'), findsOneWidget);
    final opened = await _activeAlert(database);
    DeliveryStatus statusOf(String caregiverId) => opened.deliveries
        .singleWhere((receipt) => receipt.caregiverId == caregiverId)
        .status;
    expect(statusOf('caregiver_maria'), DeliveryStatus.seen);
    expect(statusOf('caregiver_nikos'), DeliveryStatus.delivered);

    // Back in Grandpa's role, SOS sent shows both paths.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.longPress(find.text('GranPal'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Switch role (keep data)');
    await _tap(tester, AppRole.elder.label);
    await tester.ensureVisible(find.text('View active SOS'));
    await tester.pumpAndSettle();
    await _tap(tester, 'View active SOS');
    expect(find.text('Seen'), findsOneWidget);
    expect(find.text('Delivered'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Delivered'), findsOneWidget);
  });

  testWidgets('receipts of an open SOS resume when the app reopens', (
    tester,
  ) async {
    // The app was closed (force-stop) while the receipts were still on
    // Sending: the saved SOS is open and nothing is advancing it.
    final database = InMemoryGranPalDatabase();
    await database.initialize(referenceTime: _now);
    await database.saveSettings(const AppSettings(selectedRole: AppRole.elder));
    final caregivers = await database.getCaregivers(elderId: 'grandpa');
    await database.upsertAlert(
      AlertEvent(
        id: 'alert_open_sos',
        elderId: 'grandpa',
        type: AlertType.sosSent,
        tone: AlertTone.danger,
        title: 'Grandpa needs help',
        subtitle: 'Emergency SOS sent by Grandpa',
        timestamp: _now,
        isActive: true,
        deliveries: [
          for (final caregiver in caregivers)
            if (!caregiver.isPendingInvitation)
              AlertDeliveryReceipt(
                caregiverId: caregiver.id,
                caregiverName: caregiver.name,
                caregiverInitial: caregiver.initial,
                relationship: caregiver.relationship,
                status: DeliveryStatus.sending,
              ),
        ],
      ),
    );

    await _launchAsElder(tester, storage: database);
    // E1 opens as usual; E5 is not opened.
    expect(find.text('View active SOS'), findsOneWidget);
    expect(find.text('Help is on the way'), findsNothing);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    final alert = await _activeAlert(database);
    expect(alert.id, 'alert_open_sos');
    expect(alert.deliveries, isNotEmpty);
    expect(
      alert.deliveries.every(
        (receipt) => receipt.status == DeliveryStatus.delivered,
      ),
      isTrue,
    );
  });

  testWidgets('with location sharing off, SOS sends no location', (
    tester,
  ) async {
    final database = InMemoryGranPalDatabase();
    await database.initialize(referenceTime: _now);
    final grandpa = (await database.getPeople()).singleWhere(
      (person) => person.id == 'grandpa',
    );
    await database.upsertPerson(
      grandpa.copyWith(isLocationSharingEnabled: false),
    );

    await _launchAsElder(tester, storage: database);
    expect(find.text('Location sharing is off'), findsOneWidget);
    await _holdSos(tester);

    expect(find.text('Location not shared'), findsOneWidget);
    expect(find.text('Location sharing is off.'), findsOneWidget);
    expect(find.text('Your location was shared'), findsNothing);
    expect((await _activeAlert(database)).location, isNull);
  });

  testWidgets('E2 and E5 put the urgent action first, as in Figma', (
    tester,
  ) async {
    await _launchAsElder(tester);
    await _triggerFall(tester);
    expect(find.text('Possible fall detected'), findsOneWidget);
    expect(
      find.text('If you do not answer, we will alert Maria and Nikos.'),
      findsOneWidget,
    );
    final help = tester.widget<GranPalActionButton>(
      find.widgetWithText(GranPalActionButton, 'I need help'),
    );
    final ok = tester.widget<GranPalActionButton>(
      find.widgetWithText(GranPalActionButton, 'I’m OK'),
    );
    expect(help.style, ActionButtonStyle.emergency);
    expect(ok.style, ActionButtonStyle.secondary);
    expect(
      tester.getTopLeft(find.text('I need help')).dy,
      lessThan(tester.getTopLeft(find.text('I’m OK')).dy),
    );

    await _tap(tester, 'I need help');
    final call112 = find.widgetWithText(
      GranPalActionButton,
      'Call 112 (simulation)',
    );
    final callMaria = find.widgetWithText(GranPalActionButton, 'Call Maria');
    final cancel = find.widgetWithText(
      GranPalActionButton,
      'Cancel – I’m fine',
    );
    expect(
      tester.widget<GranPalActionButton>(call112).style,
      ActionButtonStyle.emergency,
    );
    expect(
      tester.widget<GranPalActionButton>(callMaria).style,
      ActionButtonStyle.secondary,
    );
    expect(
      tester.widget<GranPalActionButton>(cancel).style,
      ActionButtonStyle.tertiary,
    );
    final top112 = tester.getTopLeft(call112).dy;
    final topMaria = tester.getTopLeft(callMaria).dy;
    expect(top112, lessThan(topMaria));
    expect(topMaria, lessThan(tester.getTopLeft(cancel).dy));
    expect(find.text('Your location was shared'), findsOneWidget);
  });

  testWidgets('the countdown turns urgent for the last 5 seconds', (
    tester,
  ) async {
    await _launchAsElder(tester);
    await _triggerFall(tester);
    expect(find.text('20 seconds left'), findsOneWidget);
    Text label() => tester.widget<Text>(
      find.descendant(
        of: find.byType(GranPalCountdown),
        matching: find.byType(Text),
      ),
    );
    expect(label().style?.color, GranPalColors.textPrimary);

    await tester.pump(const Duration(seconds: 15));
    expect(find.text('5 seconds left'), findsOneWidget);
    expect(label().style?.color, GranPalColors.statusDanger);
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('1 second left'), findsOneWidget);
    await _tap(tester, 'I’m OK');
  });

  testWidgets('SOS shows Keep holding and fits at 200% text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _launchAsElder(tester);
    final sos = find.byType(SosHoldButton);
    await tester.scrollUntilVisible(
      sos,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Hold 2 seconds'), findsOneWidget);

    final hold = await tester.startGesture(tester.getCenter(sos));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Keep holding'), findsOneWidget);
    final circle = tester.widget<DecoratedBox>(
      find.descendant(of: sos, matching: find.byType(DecoratedBox)).first,
    );
    expect(
      (circle.decoration as BoxDecoration).color,
      GranPalColors.emergencyPressed,
    );
    await hold.up();
    await tester.pumpAndSettle();
    expect(find.text('Hold 2 seconds'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('accessible SOS names who will be alerted', (tester) async {
    await _launchAsElder(tester);
    tester
        .widget<SosHoldButton>(find.byType(SosHoldButton))
        .onAccessibleActivate();
    await tester.pumpAndSettle();
    expect(find.text('Send SOS to Maria and Nikos?'), findsOneWidget);
    await _tap(tester, 'Go back');
    expect(
      find.textContaining(RegExp(r'^Good (morning|afternoon|evening)!$')),
      findsOneWidget,
    );
  });
}
