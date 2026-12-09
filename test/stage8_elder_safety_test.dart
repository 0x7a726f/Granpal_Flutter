import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/data.dart';
import 'package:granpal/main.dart';
import 'package:granpal/widgets/atoms/sos_hold_button.dart';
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

void main() {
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

    expect(find.text('Hello, Grandpa'), findsOneWidget);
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
      expect(find.text('Near Syntagma, Athens').hitTestable(), findsOneWidget);
      final started = await _activeAlert(database);
      expect(started.type, AlertType.sosSent);
      expect(started.deliveries.map((receipt) => receipt.status), [
        DeliveryStatus.sending,
        DeliveryStatus.sending,
      ]);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('Delivered'), findsNWidgets(2));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('Seen'), findsNWidgets(2));
      final seen = await _activeAlert(database);
      expect(seen.id, started.id);
      expect(
        seen.deliveries.every(
          (receipt) => receipt.status == DeliveryStatus.seen,
        ),
        isTrue,
      );

      await tester.ensureVisible(find.text('Call 112 (simulation)'));
      await tester.pumpAndSettle();
      await _tap(tester, 'Call 112 (simulation)');
      expect(find.text('112 call simulation'), findsOneWidget);
      await _tap(tester, 'Return to alert');
      expect(find.text('SOS sent'), findsOneWidget);

      await tester.ensureVisible(find.text('Cancel alert'));
      await tester.pumpAndSettle();
      await _tap(tester, 'Cancel alert');
      await _tap(tester, 'Keep alert');
      expect((await _activeAlert(database)).id, started.id);
      await _tap(tester, 'Cancel alert');
      await _tap(tester, "Yes, I'm fine");
      await tester.pump(const Duration(seconds: 5));

      expect(find.text('Hello, Grandpa'), findsOneWidget);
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
    await _tap(tester, 'Voice reply');
    expect(_voiceDialog, findsOneWidget);
    expect(find.text('Choose a response to simulate speech.'), findsOneWidget);
    await tester.tap(
      find.descendant(of: _voiceDialog, matching: find.text("I'm OK")),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 20));

    expect(find.text('Hello, Grandpa'), findsOneWidget);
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
      await _tap(tester, 'Voice reply');
      expect(_voiceDialog, findsOneWidget);
      await tester.pump(const Duration(seconds: 18));
      expect(find.text('SOS sent'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(find.text('SOS sent'), findsOneWidget);
      expect(_voiceDialog, findsNothing);
      expect(find.text('No answer to the safety check'), findsOneWidget);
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
    await _tap(tester, 'Voice reply');
    expect(
      find.descendant(of: _voiceDialog, matching: find.text('Remind me later')),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(of: _voiceDialog, matching: find.text("I've taken it")),
    );
    await tester.pumpAndSettle();

    expect(find.text('Hello, Grandpa'), findsOneWidget);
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

    await tester.pump(const Duration(seconds: 2));
    expect(database.deliveryWriteStarted, isTrue);
    await tester.ensureVisible(find.text('Cancel alert'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Cancel alert');
    await _tap(tester, "Yes, I'm fine");
    expect(find.text('SOS sent'), findsOneWidget);

    database.allowDeliveryWrite.complete();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));
    final cancelled = (await database.getAlerts()).singleWhere(
      (alert) => alert.id == started.id,
    );
    expect(cancelled.type, AlertType.sosCancelled);
    expect(cancelled.isActive, isFalse);
    expect(find.text('Hello, Grandpa'), findsOneWidget);
  });
}
