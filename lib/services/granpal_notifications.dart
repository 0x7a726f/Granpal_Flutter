import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_10y.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../data/models/alert_event.dart';
import '../data/models/medication.dart';
import '../data/models/medication_day.dart';
import '../theme/granpal_colors.dart';

/// Android notification channel categories used by GranPal.
enum NotificationChannelKind {
  /// Grandpa's scheduled medication reminders and 15-minute snoozes.
  medication,

  /// Urgent caregiver alerts for active falls or SOS emergencies.
  emergency,

  /// Caregiver alerts for false alarms, missed doses, and F14 suggestions.
  caregiverAlert,
}

/// Destination opened when the user taps a GranPal notification.
enum NotificationTapAction {
  /// Opens E4 for the scheduled or snoozed medication.
  elderMedicationReminder,

  /// Opens C5 for the emergency alert (and marks Maria Seen on E5).
  caregiverEmergency,

  /// Opens C10 Alerts history (false alarm or missed medication).
  caregiverAlerts,

  /// Opens C3 Medications tab and the C3a reminder suggestion dialog.
  caregiverSuggestion,
}

/// Parsed payload carried by a GranPal notification tap.
class NotificationTapTarget {
  const NotificationTapTarget._({required this.action, this.targetId});

  const NotificationTapTarget.elderMedicationReminder(String medicationId)
    : this._(
        action: NotificationTapAction.elderMedicationReminder,
        targetId: medicationId,
      );

  const NotificationTapTarget.caregiverEmergency(String alertId)
    : this._(
        action: NotificationTapAction.caregiverEmergency,
        targetId: alertId,
      );

  const NotificationTapTarget.caregiverAlerts()
    : this._(action: NotificationTapAction.caregiverAlerts);

  const NotificationTapTarget.caregiverSuggestion(String medicationId)
    : this._(
        action: NotificationTapAction.caregiverSuggestion,
        targetId: medicationId,
      );

  final NotificationTapAction action;
  final String? targetId;

  String encode() => switch (action) {
    NotificationTapAction.elderMedicationReminder => 'med:$targetId',
    NotificationTapAction.caregiverEmergency => 'emergency:$targetId',
    NotificationTapAction.caregiverAlerts => 'alerts',
    NotificationTapAction.caregiverSuggestion => 'suggestion:$targetId',
  };

  static NotificationTapTarget? tryParse(String? payload) {
    if (payload == null) return null;
    final trimmed = payload.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed == 'alerts') {
      return const NotificationTapTarget.caregiverAlerts();
    }
    final colon = trimmed.indexOf(':');
    if (colon <= 0 || colon == trimmed.length - 1) return null;
    final prefix = trimmed.substring(0, colon);
    final id = trimmed.substring(colon + 1);
    return switch (prefix) {
      'med' => NotificationTapTarget.elderMedicationReminder(id),
      'emergency' => NotificationTapTarget.caregiverEmergency(id),
      'suggestion' => NotificationTapTarget.caregiverSuggestion(id),
      _ => null,
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NotificationTapTarget &&
          action == other.action &&
          targetId == other.targetId;

  @override
  int get hashCode => Object.hash(action, targetId);

  @override
  String toString() => 'NotificationTapTarget($action, $targetId)';
}

/// One planned future medication notification (regular dose time or snooze).
class PlannedMedicationReminder {
  const PlannedMedicationReminder({
    required this.id,
    required this.medicationId,
    required this.scheduledAt,
    required this.title,
    required this.body,
    required this.payload,
    required this.isSnooze,
  });

  final int id;
  final String medicationId;
  final DateTime scheduledAt;
  final String title;
  final String body;
  final String payload;
  final bool isSnooze;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlannedMedicationReminder &&
          id == other.id &&
          medicationId == other.medicationId &&
          scheduledAt == other.scheduledAt &&
          title == other.title &&
          body == other.body &&
          payload == other.payload &&
          isSnooze == other.isSnooze;

  @override
  int get hashCode => Object.hash(
    id,
    medicationId,
    scheduledAt,
    title,
    body,
    payload,
    isSnooze,
  );
}

/// The platform engine behind [GranPalNotifications]. Tests replace it with a
/// fake so `flutter test` never touches Android.
abstract class NotificationEngine {
  /// Initializes the notification plugin and registers [onTap] for foreground
  /// and background taps. Returns the payload that cold-launched the app, if
  /// any.
  Future<String?> initialize({required void Function(String payload) onTap});

  /// Requests Android 13+ notification permission. Returns `true` when granted
  /// or no prompt is needed, and `false` when unavailable or refused.
  Future<bool> requestPermission();

  /// Shows an immediate notification.
  Future<void> show({
    required int id,
    required NotificationChannelKind channel,
    required String title,
    required String body,
    required String payload,
  });

  /// Schedules a future notification at local time [scheduledAt].
  Future<void> schedule({
    required int id,
    required NotificationChannelKind channel,
    required DateTime scheduledAt,
    required String title,
    required String body,
    required String payload,
  });

  /// Cancels one shown or scheduled notification by [id].
  Future<void> cancel(int id);

  /// Cancels all shown and scheduled notifications.
  Future<void> cancelAll();
}

/// Android local notifications through `flutter_local_notifications` and
/// `timezone`.
///
/// The web preview does not initialize or show notifications, as decided in
/// `plan.md`.
class LocalNotificationsEngine implements NotificationEngine {
  static const _smallIcon = 'ic_stat_granpal';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  bool _timeZonesReady = false;
  void Function(String payload)? _onTap;

  void _ensureTimeZones() {
    if (_timeZonesReady) return;
    tz_data.initializeTimeZones();
    _timeZonesReady = true;
  }

  @override
  Future<String?> initialize({
    required void Function(String payload) onTap,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    _onTap = onTap;
    _ensureTimeZones();

    if (!_initialized) {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings(_smallIcon),
        ),
        onDidReceiveNotificationResponse: (response) {
          final payload = response.payload;
          if (payload != null && payload.isNotEmpty) {
            _onTap?.call(payload);
          }
        },
      );
      _initialized = true;
    }

    final launchDetails = await _plugin.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp == true) {
      final payload = launchDetails?.notificationResponse?.payload;
      if (payload != null && payload.isNotEmpty) {
        return payload;
      }
    }
    return null;
  }

  @override
  Future<bool> requestPermission() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return await android?.requestNotificationsPermission() ?? false;
  }

  @override
  Future<void> show({
    required int id,
    required NotificationChannelKind channel,
    required String title,
    required String body,
    required String payload,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: _detailsFor(channel),
      payload: payload,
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
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    _ensureTimeZones();
    // Convert the exact local instant to UTC (Etc/UTC is always recognised by
    // Android's ZoneId.of without needing an extra native timezone plugin).
    final when = tz.TZDateTime.from(scheduledAt.toUtc(), tz.UTC);
    if (!when.isAfter(tz.TZDateTime.now(tz.UTC))) return;

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    final canExact = await android?.canScheduleExactNotifications() ?? false;
    // Re-check after awaiting the platform call so a millisecond tick past
    // `when` never trips flutter_local_notifications' future-date ArgumentError.
    if (!when.isAfter(tz.TZDateTime.now(tz.UTC))) return;
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: when,
        notificationDetails: _detailsFor(channel),
        androidScheduleMode: canExact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        payload: payload,
      );
    } on ArgumentError {
      // Timestamp slipped into the past between the check and native dispatch.
    }
  }

  @override
  Future<void> cancel(int id) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    await _plugin.cancel(id: id);
  }

  @override
  Future<void> cancelAll() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    await _plugin.cancelAll();
  }

  static NotificationDetails _detailsFor(NotificationChannelKind channel) {
    final android = switch (channel) {
      NotificationChannelKind.medication => const AndroidNotificationDetails(
        'granpal_medications',
        'Medication reminders',
        channelDescription: 'Reminders when it is time for Grandpa’s medicine.',
        importance: Importance.high,
        priority: Priority.high,
        icon: _smallIcon,
        color: GranPalColors.actionPrimary,
      ),
      NotificationChannelKind.emergency => const AndroidNotificationDetails(
        'granpal_emergency',
        'Emergency alerts',
        channelDescription:
            'Urgent alerts when Grandpa needs help or may have fallen.',
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.alarm,
        icon: _smallIcon,
        color: GranPalColors.statusDanger,
      ),
      NotificationChannelKind.caregiverAlert => const AndroidNotificationDetails(
        'granpal_caregiver_alerts',
        'Caregiver updates',
        channelDescription:
            'Missed medication alerts, false alarms, and reminder suggestions.',
        importance: Importance.high,
        priority: Priority.high,
        icon: _smallIcon,
        color: GranPalColors.actionPrimary,
      ),
    };
    return NotificationDetails(android: android);
  }
}

/// Thin wrapper over local Android notifications for Grandpa's medication
/// reminders and Maria's alerts.
///
/// On the web preview and in tests with [UnavailableNotificationEngine], every
/// method is a safe no-op.
abstract final class GranPalNotifications {
  /// The engine in use. Tests replace it with a fake.
  @visibleForTesting
  static NotificationEngine engine = LocalNotificationsEngine();

  static final Map<int, PlannedMedicationReminder> _scheduledReminders = {};
  static final Set<String> _clearedConfirmedToday = {};
  static final Set<String> _clearedSnoozedToday = {};
  static int? _lastClearedDayKey;
  static Future<void>? _activeSync;

  static Future<void> _enqueueSync(Future<void> Function() task) {
    final previous = _activeSync;
    late final Future<void> current;
    current =
        (previous == null
                ? Future<void>.sync(task)
                : previous.catchError((Object _) {}).then((_) => task()))
            .whenComplete(() {
              if (identical(_activeSync, current)) {
                _activeSync = null;
              }
            });
    _activeSync = current;
    return current;
  }

  /// Initializes the notification plugin, registers [onTap], and delivers any
  /// tap payload that cold-launched the app.
  static Future<bool> initialize({
    required void Function(NotificationTapTarget target) onTap,
  }) async {
    void dispatch(String payload) {
      final target = NotificationTapTarget.tryParse(payload);
      if (target != null) onTap(target);
    }

    try {
      final launchPayload = await engine.initialize(onTap: dispatch);
      if (launchPayload != null) dispatch(launchPayload);
      return true;
    } on Exception {
      return false;
    }
  }

  /// Requests Android notification permission once when available.
  static Future<bool> requestPermission() async {
    try {
      return await engine.requestPermission();
    } on Exception {
      return false;
    }
  }

  /// Plans the future dose and snooze notifications for [medications] at [now].
  ///
  /// Regular dose IDs alternate by calendar day parity so scheduling tomorrow's
  /// dose after today's reminder fires does not overwrite today's visible
  /// notification before Grandpa acts on it.
  @visibleForTesting
  static Map<int, PlannedMedicationReminder> planMedicationReminders(
    Iterable<Medication> medications, {
    required DateTime now,
  }) {
    final planned = <int, PlannedMedicationReminder>{};
    for (final med in medications) {
      final next = _nextScheduledDose(med, now);
      if (next != null) {
        final id = doseNotificationId(med.id, next.dayKey);
        final timeLabel = formatTime24h(next.hour, next.minute);
        planned[id] = PlannedMedicationReminder(
          id: id,
          medicationId: med.id,
          scheduledAt: next.when,
          title: 'Time for ${med.name}',
          body: '${med.dosage} · $timeLabel',
          payload: NotificationTapTarget.elderMedicationReminder(med.id)
              .encode(),
          isSnooze: false,
        );
      }

      final snoozedUntil = med.snoozedUntil;
      if (snoozedUntil != null &&
          snoozedUntil.isAfter(now) &&
          med.todayStatus != MedicationStatus.confirmed) {
        final snoozeId = snoozeNotificationId(med.id);
        planned[snoozeId] = PlannedMedicationReminder(
          id: snoozeId,
          medicationId: med.id,
          scheduledAt: snoozedUntil,
          title: 'Time for ${med.name}',
          body: '${med.dosage} · ${med.formattedTime}',
          payload: NotificationTapTarget.elderMedicationReminder(med.id)
              .encode(),
          isSnooze: true,
        );
      }
    }
    return planned;
  }

  /// Synchronizes Android's scheduled medication reminders with [medications],
  /// sending only diffs so minute-by-minute UI refreshes stay cheap.
  ///
  /// Serialized with [cancelAll] through an internal queue so overlapping
  /// resumes, confirmations, or resets can never race across awaits.
  static Future<void> syncMedicationReminders(
    Iterable<Medication> medications, {
    required DateTime now,
  }) {
    final medList = medications.toList(growable: false);
    return _enqueueSync(() => _syncMedicationRemindersLocked(medList, now));
  }

  static Future<void> _syncMedicationRemindersLocked(
    List<Medication> medList,
    DateTime now,
  ) async {
    final desired = planMedicationReminders(medList, now: now);
    final todayKey = medicationDayKey(now);

    if (_lastClearedDayKey != todayKey) {
      _clearedConfirmedToday.clear();
      _clearedSnoozedToday.clear();
      _lastClearedDayKey = todayKey;
    }

    try {
      // Dismiss today's fired reminder (and snooze) once a dose is confirmed,
      // and dismiss today's initial reminder when Grandpa taps "Remind me later"
      // so the shade won't accumulate two identical reminders once snooze fires.
      for (final med in medList) {
        final todayKeyToken = '${med.id}:$todayKey';
        final todayId = doseNotificationId(med.id, todayKey);
        final snoozeId = snoozeNotificationId(med.id);
        if (med.todayStatus == MedicationStatus.confirmed) {
          if (_clearedConfirmedToday.add(todayKeyToken)) {
            await engine.cancel(todayId);
            await engine.cancel(snoozeId);
            _scheduledReminders.remove(todayId);
            _scheduledReminders.remove(snoozeId);
          }
          _clearedSnoozedToday.remove(todayKeyToken);
        } else {
          _clearedConfirmedToday.remove(todayKeyToken);
          final hasActiveSnooze =
              med.snoozedUntil != null && med.snoozedUntil!.isAfter(now);
          if (hasActiveSnooze) {
            if (_clearedSnoozedToday.add(todayKeyToken)) {
              await engine.cancel(todayId);
              _scheduledReminders.remove(todayId);
            }
          } else {
            _clearedSnoozedToday.remove(todayKeyToken);
          }
        }
      }

      // Cancel scheduled alarms that are no longer desired while still in the
      // future. Fired notifications (regular dose or snooze whose scheduledAt
      // has passed) remain visible in the shade until Grandpa acts on them.
      final staleIds = _scheduledReminders.keys
          .where((id) => !desired.containsKey(id))
          .toList(growable: false);
      for (final id in staleIds) {
        final previous = _scheduledReminders.remove(id)!;
        if (previous.scheduledAt.isAfter(now)) {
          await engine.cancel(id);
        }
      }

      // Schedule newly added or changed notifications.
      for (final entry in desired.entries) {
        final plan = entry.value;
        if (_scheduledReminders[entry.key] == plan) continue;
        await engine.schedule(
          id: plan.id,
          channel: NotificationChannelKind.medication,
          scheduledAt: plan.scheduledAt,
          title: plan.title,
          body: plan.body,
          payload: plan.payload,
        );
        _scheduledReminders[entry.key] = plan;
      }
    } on Exception {
      // Notifications are best-effort; never block app screens if unavailable.
    }
  }

  /// Notifies Maria of an active fall or SOS emergency; tapping opens C5.
  static Future<void> showEmergencyAlert(AlertEvent alert) async {
    try {
      await engine.show(
        id: emergencyNotificationId(alert.id),
        channel: NotificationChannelKind.emergency,
        title: alert.title,
        body: alert.detailText ?? alert.subtitle,
        payload: NotificationTapTarget.caregiverEmergency(alert.id).encode(),
      );
    } on Exception {
      // Safe no-op when notifications are unavailable.
    }
  }

  /// Dismisses the active emergency notification and notifies Maria that
  /// Grandpa cancelled the alert; tapping opens C10.
  static Future<void> showEmergencyCancelled(
    AlertEvent alert, {
    required String elderName,
  }) async {
    try {
      await engine.cancel(emergencyNotificationId(alert.id));
      await engine.show(
        id: cancelledNotificationId(alert.id),
        channel: NotificationChannelKind.caregiverAlert,
        title: 'False alarm, $elderName is fine',
        body: alert.subtitle,
        payload: const NotificationTapTarget.caregiverAlerts().encode(),
      );
    } on Exception {
      // Safe no-op when notifications are unavailable.
    }
  }

  /// Notifies Maria of a missed dose (only called when the C9 switch is on);
  /// tapping opens C10.
  static Future<void> showMissedMedicationAlert(AlertEvent alert) async {
    try {
      await engine.show(
        id: missedMedicationNotificationId(alert.id),
        channel: NotificationChannelKind.caregiverAlert,
        title: 'Missed medication',
        body: '${alert.title} · ${alert.subtitle}',
        payload: const NotificationTapTarget.caregiverAlerts().encode(),
      );
    } on Exception {
      // Safe no-op when notifications are unavailable.
    }
  }

  /// Notifies Maria of a new F14 reminder time suggestion (only called when the
  /// C9 switch is on); tapping opens C3a.
  static Future<void> showReminderSuggestion(
    ReminderTimeSuggestion suggestion,
  ) async {
    try {
      await engine.show(
        id: suggestionNotificationId(suggestion.medicationId),
        channel: NotificationChannelKind.caregiverAlert,
        title: suggestion.title,
        body: suggestion.shortReason,
        payload: NotificationTapTarget.caregiverSuggestion(
          suggestion.medicationId,
        ).encode(),
      );
    } on Exception {
      // Safe no-op when notifications are unavailable.
    }
  }

  /// Dismisses a stale F14 reminder suggestion notification once Maria answers
  /// C3a in the app.
  static Future<void> cancelReminderSuggestion(String medicationId) async {
    try {
      await engine.cancel(suggestionNotificationId(medicationId));
    } on Exception {
      // Safe no-op when notifications are unavailable.
    }
  }

  /// Cancels all shown and scheduled GranPal notifications (e.g. demo reset).
  static Future<void> cancelAll() => _enqueueSync(() async {
    _scheduledReminders.clear();
    _clearedConfirmedToday.clear();
    _clearedSnoozedToday.clear();
    _lastClearedDayKey = null;
    try {
      await engine.cancelAll();
    } on Exception {
      // Safe no-op when notifications are unavailable.
    }
  });

  static ({int dayKey, DateTime when, int hour, int minute})?
  _nextScheduledDose(Medication med, DateTime now) {
    final todayKey = medicationDayKey(now);
    if (med.isScheduledOn(now) &&
        med.todayStatus != MedicationStatus.confirmed) {
      final todayAt = DateTime(
        now.year,
        now.month,
        now.day,
        med.scheduledHour,
        med.scheduledMinute,
      );
      if (todayAt.isAfter(now)) {
        return (
          dayKey: todayKey,
          when: todayAt,
          hour: med.scheduledHour,
          minute: med.scheduledMinute,
        );
      }
    }

    for (var offset = 1; offset <= 7; offset++) {
      final candidate = DateTime(now.year, now.month, now.day + offset);
      if (!med.isScheduledOn(candidate)) continue;
      final candidateKey = medicationDayKey(candidate);
      final useNextDay =
          med.suggestionDecision == ReminderSuggestionDecision.accepted &&
          med.nextDayScheduleEffectiveDay != null &&
          med.nextDayScheduledHour != null &&
          med.nextDayScheduledMinute != null &&
          candidateKey >= med.nextDayScheduleEffectiveDay!;
      final hour = useNextDay ? med.nextDayScheduledHour! : med.scheduledHour;
      final minute = useNextDay
          ? med.nextDayScheduledMinute!
          : med.scheduledMinute;
      return (
        dayKey: candidateKey,
        when: DateTime(
          candidate.year,
          candidate.month,
          candidate.day,
          hour,
          minute,
        ),
        hour: hour,
        minute: minute,
      );
    }
    return null;
  }

  /// Deterministic notification ID for a medication's regular dose on [dayKey].
  /// Uses a continuous UTC day count so consecutive days and +7-day weekly
  /// intervals always alternate parity even across 31-day month boundaries.
  @visibleForTesting
  static int doseNotificationId(String medicationId, int dayKey) {
    final epochDay = DateTime.utc(
      dayKey ~/ 10000,
      dayKey ~/ 100 % 100,
      dayKey % 100,
    ).difference(DateTime.utc(2020, 1, 1)).inDays;
    return (epochDay.isEven ? 100000 : 150000) +
        _stableBucket(medicationId, 50000);
  }

  /// Deterministic notification ID for a medication's 15-minute snooze.
  @visibleForTesting
  static int snoozeNotificationId(String medicationId) =>
      200000 + _stableBucket(medicationId, 100000);

  /// Deterministic notification ID for an active emergency alert.
  @visibleForTesting
  static int emergencyNotificationId(String alertId) =>
      300000 + _stableBucket(alertId, 100000);

  /// Deterministic notification ID for a cancelled emergency alert.
  @visibleForTesting
  static int cancelledNotificationId(String alertId) =>
      400000 + _stableBucket(alertId, 100000);

  /// Deterministic notification ID for a missed medication alert.
  @visibleForTesting
  static int missedMedicationNotificationId(String alertId) =>
      500000 + _stableBucket(alertId, 100000);

  /// Deterministic notification ID for an F14 reminder suggestion.
  @visibleForTesting
  static int suggestionNotificationId(String medicationId) =>
      600000 + _stableBucket(medicationId, 100000);

  static int _stableBucket(String key, int modulo) {
    var hash = 0x811c9dc5;
    for (final unit in key.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash % modulo;
  }

  @visibleForTesting
  static void resetForTest() {
    _scheduledReminders.clear();
    _clearedConfirmedToday.clear();
    _clearedSnoozedToday.clear();
    _lastClearedDayKey = null;
    _activeSync = null;
  }
}
