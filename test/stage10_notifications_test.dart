import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    show
        AndroidNotificationAction,
        DidReceiveBackgroundNotificationResponseCallback;
import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/data.dart';
import 'package:granpal/main.dart';
import 'package:granpal/services/elder_location_service.dart';
import 'package:granpal/services/granpal_notifications.dart';
import 'package:material_ui/material_ui.dart';

class _ShownNotification {
  const _ShownNotification({
    required this.id,
    required this.channel,
    required this.title,
    required this.body,
    required this.payload,
  });

  final int id;
  final NotificationChannelKind channel;
  final String title;
  final String body;
  final String payload;
}

class _ScheduledCall {
  const _ScheduledCall({
    required this.id,
    required this.channel,
    required this.scheduledAt,
    required this.title,
    required this.body,
    required this.payload,
  });

  final int id;
  final NotificationChannelKind channel;
  final DateTime scheduledAt;
  final String title;
  final String body;
  final String payload;
}

class _FakeNotificationEngine implements NotificationEngine {
  _FakeNotificationEngine({
    this.launchPayload,
    this.grantPermission = true,
    this.onScheduleHook,
  });

  final String? launchPayload;
  final bool grantPermission;
  final Future<void> Function(int id)? onScheduleHook;

  int initializeCount = 0;
  int permissionRequestCount = 0;
  int cancelAllCount = 0;
  final List<_ShownNotification> shown = [];
  final List<_ScheduledCall> scheduledCalls = [];
  final Map<int, _ScheduledCall> activeScheduled = {};
  final List<int> cancelledIds = [];
  final List<String> events = [];
  NotificationTapCallback? _onTap;
  NotificationEngine? _previous;

  void install() {
    _previous = GranPalNotifications.engine;
    GranPalNotifications.resetForTest();
    GranPalNotifications.engine = this;
  }

  void uninstall() {
    final previous = _previous;
    if (previous != null) GranPalNotifications.engine = previous;
    GranPalNotifications.resetForTest();
  }

  void tapPayload(String payload, {String? actionId}) {
    _onTap?.call(payload, actionId);
  }

  @override
  Future<({String payload, String? actionId})?> initialize({
    required NotificationTapCallback onTap,
    DidReceiveBackgroundNotificationResponseCallback? onBackgroundResponse,
  }) async {
    initializeCount++;
    _onTap = onTap;
    final payload = launchPayload;
    return payload == null ? null : (payload: payload, actionId: null);
  }

  @override
  Future<bool> areNotificationsEnabled() async => true;

  @override
  Future<bool> requestPermission() async {
    permissionRequestCount++;
    events.add('notification_permission');
    return grantPermission;
  }

  @override
  Future<bool> canUseFullScreenIntent() async => true;

  @override
  Future<bool> requestFullScreenIntentPermission() async => true;

  @override
  Future<void> show({
    required int id,
    required NotificationChannelKind channel,
    required String title,
    required String body,
    required String payload,
    bool fullScreenIntent = false,
    bool onlyAlertOnce = false,
    bool ongoing = false,
    List<AndroidNotificationAction> actions = const [],
  }) async {
    shown.add(
      _ShownNotification(
        id: id,
        channel: channel,
        title: title,
        body: body,
        payload: payload,
      ),
    );
  }

  @override
  Future<void> schedule({
    required int id,
    required NotificationChannelKind channel,
    required DateTime scheduledAt,
    required String title,
    required String body,
    required String payload,
  }) async {
    if (onScheduleHook != null) {
      await onScheduleHook!(id);
    }
    final call = _ScheduledCall(
      id: id,
      channel: channel,
      scheduledAt: scheduledAt,
      title: title,
      body: body,
      payload: payload,
    );
    scheduledCalls.add(call);
    activeScheduled[id] = call;
  }

  @override
  Future<void> cancel(int id) async {
    cancelledIds.add(id);
    activeScheduled.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCount++;
    activeScheduled.clear();
  }
}

class _SequencedLocationEngine implements LocationEngine {
  _SequencedLocationEngine(this.events, this.permissionCompleter);

  final List<String> events;
  final Completer<bool> permissionCompleter;
  LocationEngine? _previous;

  void install() {
    _previous = ElderLocationService.engine;
    ElderLocationService.resetForTest();
    ElderLocationService.engine = this;
  }

  void uninstall() {
    final previous = _previous;
    if (previous != null) ElderLocationService.engine = previous;
    ElderLocationService.resetForTest();
  }

  @override
  Future<bool> start({
    required bool requestPermission,
    required LocationFixCallback onFix,
  }) async {
    if (requestPermission) {
      events.add('location_permission_start');
      final granted = await permissionCompleter.future;
      events.add('location_permission_done');
      return granted;
    }
    return false;
  }

  @override
  Future<void> stop() async {}
}

const _elderRoleLabel = 'I want help and reminders';
const _caregiverRoleLabel = 'I look after a loved one';

Future<void> _tap(WidgetTester tester, String label) async {
  final finder = find.text(label);
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.tap(finder.hitTestable().first);
  await tester.pumpAndSettle();
}

Future<void> _chooseDemoAction(WidgetTester tester, String label) async {
  await tester.longPress(find.text('GranPal'));
  await tester.pumpAndSettle();
  await _tap(tester, label);
}

void main() {
  group('NotificationTapTarget payload encoding (Stage 10)', () {
    test('round-trips all four GranPal notification destinations', () {
      const targets = [
        NotificationTapTarget.elderMedicationReminder('med_vitamin_d'),
        NotificationTapTarget.caregiverEmergency('alert_42'),
        NotificationTapTarget.caregiverAlerts(),
        NotificationTapTarget.caregiverSuggestion('med_vitamin_d'),
      ];
      for (final target in targets) {
        expect(NotificationTapTarget.tryParse(target.encode()), target);
      }
    });

    test('returns null for empty or unknown payloads', () {
      expect(NotificationTapTarget.tryParse(null), isNull);
      expect(NotificationTapTarget.tryParse(''), isNull);
      expect(NotificationTapTarget.tryParse('med:'), isNull);
      expect(NotificationTapTarget.tryParse(':id'), isNull);
      expect(NotificationTapTarget.tryParse('unknown:123'), isNull);
    });
  });

  group('Medication reminder planner and sync (Stage 10)', () {
    test('plans today, tomorrow across month boundary, F14 tomorrow time, weekly weekday, and snooze', () {
      // Dec 31, 2026 at 14:05 (31-day month boundary tests day-parity swap).
      final now = DateTime(2026, 12, 31, 14, 5);
      final meds = [
        // Upcoming today at 20:00
        const Medication(
          id: 'med_evening',
          elderId: 'grandpa',
          name: 'Evening medication',
          dosage: '1 tablet',
          scheduledHour: 20,
          scheduledMinute: 0,
          addedDay: 20261201,
          todayStatus: MedicationStatus.upcoming,
        ),
        // Past 14:00 today, snoozed until 14:20, with F14 accepted for Jan 1 at 14:30
        Medication(
          id: 'med_vitamin_d',
          elderId: 'grandpa',
          name: 'Vitamin D',
          dosage: '1 tablet',
          scheduledHour: 14,
          scheduledMinute: 0,
          addedDay: 20261201,
          todayStatus: MedicationStatus.pending,
          snoozedUntil: DateTime(2026, 12, 31, 14, 20),
          nextDayScheduledHour: 14,
          nextDayScheduledMinute: 30,
          nextDayScheduleEffectiveDay: 20270101,
          suggestionDecision: ReminderSuggestionDecision.accepted,
        ),
        // Weekly medication added on Friday Dec 25 -> next due Friday Jan 1
        const Medication(
          id: 'med_weekly',
          elderId: 'grandpa',
          name: 'Iron',
          dosage: '1 capsule',
          scheduledHour: 9,
          scheduledMinute: 30,
          frequency: MedicationFrequency.weekly,
          addedDay: 20261225,
          todayStatus: MedicationStatus.upcoming,
        ),
        // Confirmed early at 14:00 for an 18:00 dose -> moves to Jan 1
        const Medication(
          id: 'med_confirmed',
          elderId: 'grandpa',
          name: 'Calcium',
          dosage: '1 tablet',
          scheduledHour: 18,
          scheduledMinute: 0,
          addedDay: 20261201,
          todayStatus: MedicationStatus.confirmed,
        ),
      ];

      final planned = GranPalNotifications.planMedicationReminders(
        meds,
        now: now,
      );

      final eveningId = GranPalNotifications.doseNotificationId(
        'med_evening',
        20261231,
      );
      expect(planned[eveningId]?.scheduledAt, DateTime(2026, 12, 31, 20, 0));
      expect(planned[eveningId]?.title, 'Time for Evening medication');
      expect(planned[eveningId]?.body, '1 tablet · 20:00');
      expect(planned[eveningId]?.payload, 'med:med_evening');

      // Tomorrow's Vitamin D uses the accepted 14:30 time and a different ID
      // parity than Dec 31 (even though 20261231 and 20270101 are both odd).
      final vitDTodayId = GranPalNotifications.doseNotificationId(
        'med_vitamin_d',
        20261231,
      );
      final vitDTomorrowId = GranPalNotifications.doseNotificationId(
        'med_vitamin_d',
        20270101,
      );
      expect(vitDTomorrowId, isNot(vitDTodayId));
      expect(
        planned[vitDTomorrowId]?.scheduledAt,
        DateTime(2027, 1, 1, 14, 30),
      );
      expect(planned[vitDTomorrowId]?.body, '1 tablet · 14:30');

      // Snooze uses its own dedicated slot at 14:20.
      final vitDSnoozeId = GranPalNotifications.snoozeNotificationId(
        'med_vitamin_d',
      );
      expect(
        planned[vitDSnoozeId]?.scheduledAt,
        DateTime(2026, 12, 31, 14, 20),
      );
      expect(planned[vitDSnoozeId]?.isSnooze, isTrue);

      // Weekly Iron schedules for Friday Jan 1 at 09:30.
      final weeklyId = GranPalNotifications.doseNotificationId(
        'med_weekly',
        20270101,
      );
      expect(planned[weeklyId]?.scheduledAt, DateTime(2027, 1, 1, 9, 30));

      // Confirmed Calcium skips today's 18:00 and schedules Jan 1 18:00.
      final confirmedTomorrowId = GranPalNotifications.doseNotificationId(
        'med_confirmed',
        20270101,
      );
      expect(
        planned[confirmedTomorrowId]?.scheduledAt,
        DateTime(2027, 1, 1, 18, 0),
      );
    });

    test('sync avoids redundant schedules, preserves fired today reminder while pending, and cancels on confirm', () async {
      final fake = _FakeNotificationEngine()..install();
      addTearDown(fake.uninstall);

      const vitD = Medication(
        id: 'med_vitamin_d',
        elderId: 'grandpa',
        name: 'Vitamin D',
        dosage: '1 tablet',
        scheduledHour: 14,
        scheduledMinute: 0,
        addedDay: 20261201,
        todayStatus: MedicationStatus.upcoming,
      );

      // At 13:55, today's 14:00 reminder is scheduled once.
      await GranPalNotifications.syncMedicationReminders([
        vitD,
      ], now: DateTime(2026, 12, 17, 13, 55));
      expect(fake.scheduledCalls, hasLength(1));

      // Re-syncing 1 minute later with no change does not re-schedule.
      await GranPalNotifications.syncMedicationReminders([
        vitD,
      ], now: DateTime(2026, 12, 17, 13, 56));
      expect(fake.scheduledCalls, hasLength(1));

      final todayId = GranPalNotifications.doseNotificationId(
        'med_vitamin_d',
        20261217,
      );
      final tomorrowId = GranPalNotifications.doseNotificationId(
        'med_vitamin_d',
        20261218,
      );
      final snoozeId = GranPalNotifications.snoozeNotificationId(
        'med_vitamin_d',
      );

      // At 14:01, today's reminder has fired and stays visible while Pending;
      // tomorrow's reminder is scheduled under the alternating ID.
      await GranPalNotifications.syncMedicationReminders([
        vitD.copyWith(todayStatus: MedicationStatus.pending),
      ], now: DateTime(2026, 12, 17, 14, 1));
      expect(fake.cancelledIds, isNot(contains(todayId)));
      expect(fake.activeScheduled.containsKey(tomorrowId), isTrue);

      // Confirming today's dose cancels both today's ID and any snooze ID.
      await GranPalNotifications.syncMedicationReminders([
        vitD.copyWith(todayStatus: MedicationStatus.confirmed),
      ], now: DateTime(2026, 12, 17, 14, 5));
      expect(fake.cancelledIds, containsAll([todayId, snoozeId]));
      expect(fake.activeScheduled.containsKey(tomorrowId), isTrue);
    });

    test('fired snooze stays visible after its time passes, unfired snooze cancels if cleared, and concurrent sync + cancelAll stay serialized', () async {
      final gate = Completer<void>();
      var blockedOnce = false;
      final fake = _FakeNotificationEngine(
        onScheduleHook: (_) async {
          if (!blockedOnce) {
            blockedOnce = true;
            await gate.future;
          }
        },
      )..install();
      addTearDown(fake.uninstall);

      final snoozed = Medication(
        id: 'med_vitamin_d',
        elderId: 'grandpa',
        name: 'Vitamin D',
        dosage: '1 tablet',
        scheduledHour: 14,
        scheduledMinute: 0,
        addedDay: 20261201,
        todayStatus: MedicationStatus.pending,
        snoozedUntil: DateTime(2026, 12, 17, 14, 15),
      );

      // Start a slow sync and immediately queue cancelAll() behind it.
      final slowSync = GranPalNotifications.syncMedicationReminders([
        snoozed,
      ], now: DateTime(2026, 12, 17, 14, 0));
      final clearAll = GranPalNotifications.cancelAll();
      gate.complete();
      await Future.wait([slowSync, clearAll]);

      // cancelAll ran strictly after the slow sync, leaving nothing scheduled.
      expect(fake.activeScheduled, isEmpty);
      expect(fake.cancelAllCount, 1);

      // Schedule the snooze cleanly at 14:00 (dismisses today's initial dose
      // notification so the shade never holds two copies).
      final todayId = GranPalNotifications.doseNotificationId(
        'med_vitamin_d',
        20261217,
      );
      final snoozeId = GranPalNotifications.snoozeNotificationId(
        'med_vitamin_d',
      );
      fake.cancelledIds.clear();
      await GranPalNotifications.syncMedicationReminders([
        snoozed,
      ], now: DateTime(2026, 12, 17, 14, 0));
      expect(fake.cancelledIds, contains(todayId));
      expect(fake.activeScheduled.containsKey(snoozeId), isTrue);

      // At 14:16 (after the snooze fired at 14:15), syncing must NOT cancel
      // the visible snooze notification in the shade.
      fake.cancelledIds.clear();
      await GranPalNotifications.syncMedicationReminders([
        snoozed,
      ], now: DateTime(2026, 12, 17, 14, 16));
      expect(fake.cancelledIds, isNot(contains(snoozeId)));

      // By contrast, an UNFIRED future snooze cleared by missNextDose IS cancelled.
      final resnoozed = snoozed.copyWith(
        snoozedUntil: DateTime(2026, 12, 17, 14, 45),
      );
      await GranPalNotifications.syncMedicationReminders([
        resnoozed,
      ], now: DateTime(2026, 12, 17, 14, 30));
      fake.cancelledIds.clear();
      await GranPalNotifications.syncMedicationReminders([
        resnoozed.copyWith(
          todayStatus: MedicationStatus.missed,
          clearSnoozedUntil: true,
        ),
      ], now: DateTime(2026, 12, 17, 14, 35));
      expect(fake.cancelledIds, contains(snoozeId));
    });
  });

  group('GranPalApp notification permissions, alerts, and tap routing (Stage 10)', () {
    testWidgets(
      'requests notification permission once (after location on elder), keeps across role switch, resets on demo reset',
      (tester) async {
        final events = <String>[];
        final locationGate = Completer<bool>();
        final fakeLocation = _SequencedLocationEngine(events, locationGate)
          ..install();
        addTearDown(fakeLocation.uninstall);

        final fakeNotifications = _FakeNotificationEngine()..install();
        addTearDown(fakeNotifications.uninstall);

        await tester.pumpWidget(
          GranPalApp(clock: () => DateTime(2026, 12, 17, 10, 0)),
        );
        await tester.pumpAndSettle();

        // Still on S0: no permission prompt yet.
        expect(fakeNotifications.permissionRequestCount, 0);

        // Pick Grandpa: location permission runs first; notification permission
        // waits so the two Android dialogs never collide.
        await tester.tap(find.text(_elderRoleLabel));
        await tester.pump();
        await tester.pump();
        expect(events, ['location_permission_start']);
        expect(fakeNotifications.permissionRequestCount, 0);

        locationGate.complete(true);
        await tester.pumpAndSettle();
        expect(events, [
          'location_permission_start',
          'location_permission_done',
        ]);
        expect(fakeNotifications.permissionRequestCount, 1);

        // Switch role (keep data) -> Caregiver does not re-prompt.
        await _chooseDemoAction(tester, 'Switch role (keep data)');
        await _tap(tester, _caregiverRoleLabel);
        expect(fakeNotifications.permissionRequestCount, 1);

        // Reset demo data cancels notifications and allows prompting again.
        await _chooseDemoAction(tester, 'Reset demo data');
        await _tap(tester, 'Reset');
        expect(fakeNotifications.cancelAllCount, 1);

        await _tap(tester, _caregiverRoleLabel);
        expect(fakeNotifications.permissionRequestCount, 2);
      },
    );

    testWidgets(
      'Grandpa medication reminder and 15-minute snooze schedule and tap open E4',
      (tester) async {
        final fake = _FakeNotificationEngine()..install();
        addTearDown(fake.uninstall);

        final now = DateTime(2026, 12, 17, 13, 30);
        await tester.pumpWidget(GranPalApp(clock: () => now));
        await tester.pumpAndSettle();

        // Pick Caregiver: Vitamin D (14:00) is scheduled automatically.
        await _tap(tester, _caregiverRoleLabel);
        final vitDId = GranPalNotifications.doseNotificationId(
          'med_vitamin_d',
          20261217,
        );
        final plannedVitD = fake.activeScheduled[vitDId];
        expect(plannedVitD, isNotNull);
        expect(plannedVitD!.title, 'Time for Vitamin D');
        expect(plannedVitD.scheduledAt, DateTime(2026, 12, 17, 14, 0));

        // Tapping Grandpa's notification while in Caregiver switches to Elder
        // and opens E4 for Vitamin D.
        fake.tapPayload(plannedVitD.payload);
        await tester.pumpAndSettle();
        expect(find.text('It’s time for your medication'), findsOneWidget);
        expect(find.text('Vitamin D'), findsOneWidget);

        // Tapping "Remind me later" schedules a 15-minute snooze notification.
        await _tap(tester, 'Remind me later');
        final snoozeId = GranPalNotifications.snoozeNotificationId(
          'med_vitamin_d',
        );
        final snooze = fake.activeScheduled[snoozeId];
        expect(snooze, isNotNull);
        expect(snooze!.title, 'Time for Vitamin D');
        expect(snooze.scheduledAt, now.add(const Duration(minutes: 15)));

        // Tapping the snooze notification reopens E4.
        fake.tapPayload(snooze.payload);
        await tester.pumpAndSettle();
        expect(find.text('It’s time for your medication'), findsOneWidget);
        expect(find.text('Vitamin D'), findsOneWidget);
      },
    );

    testWidgets(
      'cold launch from a medication notification opens E4 directly',
      (tester) async {
        final fake = _FakeNotificationEngine(
          launchPayload: const NotificationTapTarget.elderMedicationReminder(
            'med_vitamin_d',
          ).encode(),
        )..install();
        addTearDown(fake.uninstall);

        await tester.pumpWidget(
          GranPalApp(clock: () => DateTime(2026, 12, 17, 14, 0)),
        );
        await tester.pumpAndSettle();

        expect(find.text('It’s time for your medication'), findsOneWidget);
        expect(find.text('Vitamin D'), findsOneWidget);
      },
    );

    testWidgets(
      'emergency alert notifies Maria, tapping opens C5 and marks Maria Seen on E5; cancelling notifies False alarm and opens C10',
      (tester) async {
        final fake = _FakeNotificationEngine()..install();
        addTearDown(fake.uninstall);

        await tester.pumpWidget(
          GranPalApp(clock: () => DateTime(2026, 12, 17, 14, 15)),
        );
        await tester.pumpAndSettle();

        // Trigger a fall and answer "I need help" as Grandpa.
        await _tap(tester, _elderRoleLabel);
        await _chooseDemoAction(tester, 'Trigger fall');
        await _tap(tester, 'I need help');

        // Maria's emergency notification is shown immediately.
        final emergencyNotification = fake.shown.lastWhere(
          (item) => item.channel == NotificationChannelKind.emergency,
        );
        expect(emergencyNotification.title, 'Grandpa needs help');
        expect(emergencyNotification.payload, startsWith('emergency:'));

        // Tapping Maria's emergency notification opens C5 on the same phone.
        fake.tapPayload(emergencyNotification.payload);
        await tester.pumpAndSettle();
        expect(find.text('Emergency alert'), findsOneWidget);
        expect(find.text('Possible fall · asked for help'), findsOneWidget);

        // Return to Grandpa and open active SOS -> Maria is Seen, Nikos is Delivered.
        await tester.pageBack();
        await tester.pumpAndSettle();
        await _chooseDemoAction(tester, 'Switch role (keep data)');
        await _tap(tester, _elderRoleLabel);
        await tester.pump(const Duration(seconds: 2));
        await _tap(tester, 'View active SOS');
        expect(find.text('Seen'), findsOneWidget);
        expect(find.text('Delivered'), findsOneWidget);

        // Cancel the SOS ("Yes, I’m fine") -> active emergency notification is
        // cancelled and "False alarm, Grandpa is fine" is shown.
        await _tap(tester, 'Cancel – I’m fine');
        await _tap(tester, 'Yes, I’m fine');

        expect(fake.cancelledIds, contains(emergencyNotification.id));
        final cancelNotification = fake.shown.last;
        expect(cancelNotification.title, 'False alarm, Grandpa is fine');
        expect(cancelNotification.payload, 'alerts');

        // Tapping the false-alarm notification opens C10 Alerts.
        fake.tapPayload(cancelNotification.payload);
        await tester.pumpAndSettle();
        expect(find.text('Grandpa’s alerts'), findsOneWidget);
        expect(find.text('False alarm'), findsWidgets);
      },
    );

    testWidgets(
      'missed medication notification respects C9 switch and tapping opens C10',
      (tester) async {
        final fake = _FakeNotificationEngine()..install();
        addTearDown(fake.uninstall);

        await tester.pumpWidget(
          GranPalApp(clock: () => DateTime(2026, 12, 17, 13, 30)),
        );
        await tester.pumpAndSettle();

        await _tap(tester, _caregiverRoleLabel);

        // Default C9 switch is ON: Miss the next dose shows a notification.
        await _chooseDemoAction(tester, 'Miss the next dose');
        final missedNotification = fake.shown.lastWhere(
          (item) => item.title == 'Missed medication',
        );
        expect(missedNotification.body, contains('Vitamin D'));
        expect(missedNotification.payload, 'alerts');

        // Tapping opens C10.
        fake.tapPayload(missedNotification.payload);
        await tester.pumpAndSettle();
        expect(find.text('Grandpa’s alerts'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Turn Missed medication OFF in C9 -> missing Evening medication sends
        // no new notification.
        await tester.tap(find.widgetWithText(NavigationDestination, 'More'));
        await tester.pumpAndSettle();
        await _tap(tester, 'Notifications');
        await tester.tap(find.text('Missed medication'));
        await tester.pumpAndSettle();
        await _tap(tester, 'Save changes');
        await tester.pumpAndSettle();

        final shownBefore = fake.shown.length;
        await _chooseDemoAction(tester, 'Miss the next dose');
        expect(fake.shown.length, shownBefore);
      },
    );

    testWidgets(
      'F14 reminder suggestion notification respects C9 switch, tapping opens C3a, and accepting reschedules tomorrow',
      (tester) async {
        final fake = _FakeNotificationEngine()..install();
        addTearDown(fake.uninstall);

        await tester.pumpWidget(
          GranPalApp(clock: () => DateTime(2026, 12, 17, 14, 30)),
        );
        await tester.pumpAndSettle();

        // Confirm Vitamin D late as Grandpa (seeded 6 late days -> 7th late day).
        await _tap(tester, _elderRoleLabel);
        await _tap(tester, 'Open reminder');
        await _tap(tester, 'I’ve taken it');

        final suggestionNotification = fake.shown.lastWhere(
          (item) => item.title == 'Move Vitamin D to 14:30?',
        );
        expect(suggestionNotification.body, 'Usually confirmed around 14:30');
        expect(suggestionNotification.payload, 'suggestion:med_vitamin_d');

        // Tapping opens Caregiver -> Medications tab -> C3a dialog.
        fake.tapPayload(suggestionNotification.payload);
        await tester.pumpAndSettle();
        expect(find.text('Move Vitamin D to 14:30?'), findsWidgets);
        expect(find.text('Use 14:30'), findsOneWidget);

        // Accepting "Use 14:30" updates tomorrow's scheduled notification to
        // 14:30 and cancels the answered suggestion notification.
        await _tap(tester, 'Use 14:30');
        final tomorrowId = GranPalNotifications.doseNotificationId(
          'med_vitamin_d',
          20261218,
        );
        expect(
          fake.activeScheduled[tomorrowId]?.scheduledAt,
          DateTime(2026, 12, 18, 14, 30),
        );
        expect(
          fake.cancelledIds,
          contains(
            GranPalNotifications.suggestionNotificationId('med_vitamin_d'),
          ),
        );
      },
    );

    testWidgets(
      'F14 reminder suggestion stays silent when C9 Reminder suggestions switch is off',
      (tester) async {
        final fake = _FakeNotificationEngine()..install();
        addTearDown(fake.uninstall);

        await tester.pumpWidget(
          GranPalApp(clock: () => DateTime(2026, 12, 17, 14, 30)),
        );
        await tester.pumpAndSettle();

        await _tap(tester, _caregiverRoleLabel);
        await tester.tap(find.widgetWithText(NavigationDestination, 'More'));
        await tester.pumpAndSettle();
        await _tap(tester, 'Notifications');
        await tester.tap(find.text('Reminder suggestions'));
        await tester.pumpAndSettle();
        await _tap(tester, 'Save changes');
        await tester.pumpAndSettle();

        await _chooseDemoAction(tester, 'Switch role (keep data)');
        await _tap(tester, _elderRoleLabel);
        await _tap(tester, 'Open reminder');
        await _tap(tester, 'I’ve taken it');

        expect(
          fake.shown.where((item) => item.title.startsWith('Move ')),
          isEmpty,
        );
      },
    );
    testWidgets(
      'startup-overdue missed dose on a new day notifies Maria when C9 switch is on, without re-notifying old history',
      (tester) async {
        final fake = _FakeNotificationEngine(grantPermission: false)..install();
        addTearDown(fake.uninstall);

        // Seed the database on Dec 16, then reopen on Dec 17 at 15:05 so
        // Vitamin D (14:00) rolls over and crosses the 60-minute missed rule.
        final db = InMemoryGranPalDatabase();
        await db.initialize(referenceTime: DateTime(2026, 12, 16, 10, 0));

        // The fall service opens the same data first, for example after the
        // phone restarts. It must leave the missed doses to the app, or Maria
        // would never be notified.
        final service = GranPalRepository(
          db,
          clock: () => DateTime(2026, 12, 17, 15, 2),
        );
        addTearDown(service.dispose);
        await service.initialize(checkMissedDoses: false);

        await tester.pumpWidget(
          GranPalApp(database: db, clock: () => DateTime(2026, 12, 17, 15, 5)),
        );
        await tester.pumpAndSettle();

        final missed = fake.shown
            .where((item) => item.title == 'Missed medication')
            .toList();
        // Both Morning medication (08:00) and Vitamin D (14:00) crossed the
        // 60-minute missed deadline on Dec 17 by 15:05.
        expect(missed, hasLength(2));
        expect(
          missed.map((item) => item.body),
          unorderedEquals([
            contains('Morning medication'),
            contains('Vitamin D'),
          ]),
        );
        // Seeded past fall alert (12:31) is historical and must not re-notify.
        expect(
          fake.shown.where((item) => item.title == 'Grandpa needs help'),
          isEmpty,
        );
      },
    );

    testWidgets(
      'cold launch from a caregiver suggestion notification opens C3a when caregiver role is already saved',
      (tester) async {
        final db = InMemoryGranPalDatabase();
        await db.initialize(referenceTime: DateTime(2026, 12, 17, 14, 30));
        await db.saveSettings(
          (await db.getSettings()).copyWith(selectedRole: AppRole.caregiver),
        );

        final fake = _FakeNotificationEngine(
          launchPayload: const NotificationTapTarget.caregiverSuggestion(
            'med_vitamin_d',
          ).encode(),
        )..install();
        addTearDown(fake.uninstall);

        await tester.pumpWidget(
          GranPalApp(database: db, clock: () => DateTime(2026, 12, 17, 14, 30)),
        );
        await tester.pumpAndSettle();

        expect(find.text('Move Vitamin D to 14:30?'), findsWidgets);
        expect(find.text('Use 14:30'), findsOneWidget);
      },
    );

    testWidgets(
      'toggling C9 Reminder suggestions OFF then ON does not emit a spurious notification, and on-time Vitamin D confirmation stays silent',
      (tester) async {
        final fake = _FakeNotificationEngine()..install();
        addTearDown(fake.uninstall);

        await tester.pumpWidget(
          GranPalApp(clock: () => DateTime(2026, 12, 17, 14, 0)),
        );
        await tester.pumpAndSettle();

        await _tap(tester, _caregiverRoleLabel);
        await tester.tap(find.widgetWithText(NavigationDestination, 'More'));
        await tester.pumpAndSettle();
        await _tap(tester, 'Notifications');
        await tester.tap(find.text('Reminder suggestions'));
        await tester.pumpAndSettle();
        await _tap(tester, 'Save changes');

        // Turn Reminder suggestions back ON -> must NOT emit a surprise notification.
        await _tap(tester, 'Notifications');
        await tester.tap(find.text('Reminder suggestions'));
        await tester.pumpAndSettle();
        await _tap(tester, 'Save changes');
        expect(
          fake.shown.where((item) => item.title.startsWith('Move ')),
          isEmpty,
        );

        // Confirming Vitamin D on time at 14:00 (0 min delay) also does not
        // contradict the elder with a "Move to 14:30?" notification.
        await _chooseDemoAction(tester, 'Switch role (keep data)');
        await _tap(tester, _elderRoleLabel);
        await _tap(tester, 'Open reminder');
        await _tap(tester, 'I’ve taken it');
        expect(
          fake.shown.where((item) => item.title.startsWith('Move ')),
          isEmpty,
        );
      },
    );

    testWidgets(
      'stale weekly/confirmed medication taps are ignored cleanly, and a second notification tap replaces an open screen',
      (tester) async {
        final db = InMemoryGranPalDatabase();
        // Seed on Thursday Dec 17, add a Weekly medication, then reopen Friday Dec 18.
        await db.initialize(referenceTime: DateTime(2026, 12, 17, 10, 0));
        await db.upsertMedication(
          const Medication(
            id: 'med_weekly_thu',
            elderId: 'grandpa',
            name: 'Iron',
            dosage: '1 tablet',
            scheduledHour: 10,
            scheduledMinute: 0,
            frequency: MedicationFrequency.weekly,
            addedDay: 20261217,
            todayStatus: MedicationStatus.upcoming,
          ),
        );
        await db.saveSettings(
          (await db.getSettings()).copyWith(selectedRole: AppRole.caregiver),
        );

        final fake = _FakeNotificationEngine()..install();
        addTearDown(fake.uninstall);

        await tester.pumpWidget(
          GranPalApp(database: db, clock: () => DateTime(2026, 12, 18, 10, 0)),
        );
        await tester.pumpAndSettle();

        // Tapping Thursday's Weekly medication on Friday must NOT hijack
        // Caregiver or open a broken E4 screen.
        fake.tapPayload('med:med_weekly_thu');
        await tester.pumpAndSettle();
        expect(find.text('Care dashboard'), findsOneWidget);
        expect(find.text('It’s time for your medication'), findsNothing);

        // Tapping an already-confirmed medication (Morning medication, 08:00
        // confirmed at 08:04 -> mark confirmed first) also stays on Caregiver.
        final meds = await db.getMedications();
        final morning = meds.firstWhere((m) => m.id == 'med_morning');
        await db.upsertMedication(
          morning.copyWith(todayStatus: MedicationStatus.confirmed),
        );
        // Trigger caregiver alert so we can test second tap replacing C5.
        await _chooseDemoAction(tester, 'Trigger caregiver alert');
        final emergency = fake.shown.lastWhere(
          (item) => item.channel == NotificationChannelKind.emergency,
        );
        fake.tapPayload(emergency.payload);
        await tester.pumpAndSettle();
        expect(find.text('Emergency alert'), findsOneWidget);

        // While C5 is still open, tapping an alerts notification replaces C5 with C10.
        fake.tapPayload('alerts');
        await tester.pumpAndSettle();
        expect(find.text('Grandpa’s alerts'), findsOneWidget);
      },
    );

    testWidgets(
      'live clock tick crossing 60 minutes notifies Maria of a missed dose when C9 switch is on',
      (tester) async {
        final fake = _FakeNotificationEngine()..install();
        addTearDown(fake.uninstall);

        var now = DateTime(2026, 12, 17, 14, 59, 30);
        await tester.pumpWidget(GranPalApp(clock: () => now));
        await tester.pumpAndSettle();
        await _tap(tester, _caregiverRoleLabel);

        expect(
          fake.shown.where((item) => item.title == 'Missed medication'),
          isEmpty,
        );

        // Advance clock past 15:00 (60 min after Vitamin D 14:00) and fire the
        // next minute tick.
        now = DateTime(2026, 12, 17, 15, 0, 5);
        await tester.pump(const Duration(seconds: 31));
        await tester.pumpAndSettle();

        final missed = fake.shown
            .where((item) => item.title == 'Missed medication')
            .toList();
        expect(missed, hasLength(1));
        expect(missed.single.body, contains('Vitamin D'));
      },
    );
  });
}
