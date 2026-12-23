import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widget_previews.dart';
import 'package:material_ui/material_ui.dart';

import 'data/data.dart';
import 'data/repositories/sqflite_granpal_database.dart';
import 'screens/caregiver/caregiver_alerts_screen.dart';
import 'screens/caregiver/caregiver_home_screen.dart';
import 'screens/dev/design_gallery_screen.dart';
import 'screens/elder/elder_home_screen.dart';
import 'screens/elder/fall_check_screen.dart';
import 'screens/elder/medication_reminder_screen.dart';
import 'screens/elder/sos_sent_screen.dart';
import 'screens/elder/voice_assistant_screen.dart';
import 'screens/shared/demo_controls.dart';
import 'screens/shared/contact_actions.dart';
import 'screens/shared/role_selection_screen.dart';
import 'services/background_fall_service.dart';
import 'services/elder_location_service.dart';
import 'services/fall_detector.dart';
import 'services/granpal_notifications.dart';
import 'services/route_observer.dart';
import 'services/sos_delivery_simulator.dart';
import 'services/speech_recognition.dart';
import 'theme/theme.dart';
import 'widgets/atoms/granpal_action_button.dart';
import 'widgets/organisms/caregiver_bottom_navigation.dart';
import 'widgets/organisms/granpal_action_dialog.dart';
import 'widgets/templates/granpal_actions_layout.dart';
import 'widgets/templates/granpal_screen_fit.dart';

void main() {
  registerFontLicenses();
  BackgroundFallService.initCommunicationPort();
  final database = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? SqfliteGranPalDatabase()
      : null;
  runApp(GranPalApp(database: database));
}

/// Root widget for the GranPal Phase 3 Flutter demo.
///
/// UI components are built bottom-up following Atomic Design:
/// Tokens -> Atoms -> Molecules -> Organisms -> Templates -> Screens.
class GranPalApp extends StatefulWidget {
  const GranPalApp({super.key, this.database, this.clock});

  final GranPalDatabase? database;
  final DateTime Function()? clock;

  @override
  State<GranPalApp> createState() => _GranPalAppState();
}

class _GranPalAppState extends State<GranPalApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<CaregiverHomeScreenState> _caregiverHomeKey =
      GlobalKey<CaregiverHomeScreenState>();
  late final GranPalRepository _repository;
  late final SosDeliverySimulator _deliveries;
  late Future<void> _loaded;
  late final AppLifecycleListener _lifecycle;
  late final DateTime Function() _clock;
  Timer? _clockTimer;
  DateTime? _lastClockTick;
  bool _fallCheckOpen = false;
  bool _sosScreenOpen = false;
  Route<void>? _sosRoute;
  bool _appPaused = false;
  bool _locationTrackingActive = false;
  AppRole? _locationTrackingRole;
  AppRole? _locationAttemptedRole;
  (double, double)? _lastRawLocationFix;
  bool _fallDetectionActive = false;
  bool _fallDetectionAttempted = false;
  int _fallDetectionStartSeq = 0;
  bool _backgroundFallActive = false;
  bool _backgroundFallAttempted = false;
  bool _backgroundFallStopSynced = false;
  int _backgroundFallStartSeq = 0;
  bool _elderPermissionsQueued = false;
  bool _notificationPermissionQueued = false;
  bool _notificationsSnapshotReady = false;
  bool _startupReady = false;
  bool _lastReminderSuggestionsEnabled = true;
  String? _lastActiveEmergencyId;
  final Set<String> _knownMissedAlertIds = {};
  Set<String> _knownSuggestionKeys = {};
  final Set<String> _notifiedSuggestionKeys = {};
  Map<String, ReminderSuggestionDecision> _lastSuggestionDecisions = {};
  NotificationTapTarget? _pendingNotificationTap;
  bool _handlingNotificationTap = false;
  String? _openReminderMedicationId;
  Future<void> _permissionQueue = Future<void>.value();

  /// Names of the [_Permission]s asked so far. Saved on the phone, so a
  /// refusal is respected on the next start; only Reset demo data clears it.
  final Set<String> _askedPermissions = {};

  @override
  void initState() {
    super.initState();
    _clock = widget.clock ?? DateTime.now;
    _lastClockTick = _clock();
    _repository = GranPalRepository(
      widget.database ?? InMemoryGranPalDatabase(),
      clock: _clock,
    );
    _repository.addListener(_syncLocationTracking);
    _repository.addListener(_syncFallDetection);
    _repository.addListener(_syncNotifications);
    _deliveries = SosDeliverySimulator(_repository);
    _loaded = _initializeApp();
    _lifecycle = AppLifecycleListener(
      onResume: _onAppResumed,
      onPause: _onAppPaused,
    );
    _scheduleClockTick();
  }

  Future<void> _initializeApp() async {
    BackgroundFallService.initialize(onEvent: _onBackgroundFallEvent);
    unawaited(BackgroundFallService.setUiResumed(true));
    await GranPalNotifications.initialize(
      onTap: _onNotificationTap,
      onBackgroundResponse: granpalBackgroundNotificationResponse,
    );
    _askedPermissions.addAll(
      await BackgroundFallService.readAskedPermissions(),
    );
    await _repository.initialize();
    if (!mounted) return;
    _snapshotNotificationState(includeInitialMissedAlerts: true);
    _syncLocationTracking();
    _syncFallDetection();
    _syncNotifications();
    _resumeOpenSosDelivery();
    _startupReady = true;
    // Let FutureBuilder swap the loading indicator for the home screen before
    // routing any cold-launch notification tap or background fall handoff.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _drainPendingNotificationTap();
      if (_pendingNotificationTap == null && !_handlingNotificationTap) {
        unawaited(_syncPendingBackgroundFallState());
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  /// An SOS still open from before the app was closed (for example by a
  /// force-stop) keeps its receipts moving to Seen at start-up, without
  /// waiting for E5 to be opened again.
  void _resumeOpenSosDelivery() {
    if (_repository.activeEmergencyAlert case final open?) {
      _deliveries.start(open.id);
    }
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _lifecycle.dispose();
    _repository.removeListener(_syncLocationTracking);
    _repository.removeListener(_syncFallDetection);
    _repository.removeListener(_syncNotifications);
    unawaited(BackgroundFallService.setUiResumed(false));
    BackgroundFallService.dispose();
    unawaited(_stopLocationTracking());
    unawaited(_stopFallDetection());
    _deliveries.dispose();
    _repository.dispose();
    super.dispose();
  }

  void _scheduleClockTick({bool forceFullMinute = false}) {
    _clockTimer?.cancel();
    final now = _clock();
    final delay = forceFullMinute
        ? const Duration(minutes: 1)
        : _delayUntilNextMinute(now);
    _clockTimer = Timer(delay, _onClockTick);
  }

  static Duration _delayUntilNextMinute(DateTime now) {
    final nextMinute = now.isUtc
        ? DateTime.utc(now.year, now.month, now.day, now.hour, now.minute + 1)
        : DateTime(now.year, now.month, now.day, now.hour, now.minute + 1);
    final delay = nextMinute.difference(now);
    return delay > Duration.zero ? delay : const Duration(minutes: 1);
  }

  void _onClockTick() {
    final now = _clock();
    if (now == _lastClockTick) {
      // Avoid tight reschedules when a test passes a frozen clock near :59.
      _scheduleClockTick(forceFullMinute: true);
      return;
    }
    _lastClockTick = now;
    unawaited(_refreshForClock());
    _scheduleClockTick();
  }

  void _onAppPaused() {
    _appPaused = true;
    _clockTimer?.cancel();
    _clockTimer = null;
    unawaited(BackgroundFallService.setUiResumed(false));
    unawaited(_stopLocationTracking());
    unawaited(_stopFallDetection());
  }

  void _onAppResumed() {
    _appPaused = false;
    _locationAttemptedRole = null;
    _fallDetectionAttempted = false;
    _backgroundFallAttempted = false;
    _lastClockTick = _clock();
    unawaited(BackgroundFallService.setUiResumed(true));
    unawaited(_resumeFromBackground());
    _scheduleClockTick();
  }

  /// Syncs any background-notified emergency alert ID before reloading SQLite
  /// so `_syncNotifications()` never fires a second duplicate alarm to Maria.
  Future<void> _reloadRepositoryWithBackgroundSync({
    String? notifiedEmergencyId,
  }) async {
    final bgNotifiedId =
        notifiedEmergencyId ??
        await BackgroundFallService.readNotifiedEmergencyAlertId();
    if (!mounted || !_repository.isLoaded) return;
    // Only for an alert this screen has not loaded yet: the saved id stays
    // after the alert is closed, and would repeat its "cancelled" message.
    if (bgNotifiedId != null &&
        bgNotifiedId.isNotEmpty &&
        !_repository.alerts.any((alert) => alert.id == bgNotifiedId)) {
      _lastActiveEmergencyId = bgNotifiedId;
    }
    await _repository.reload();
  }

  Future<void> _resumeFromBackground() async {
    // Reload SQLite first in case the background fall service wrote a fresh
    // GPS fix, a banner "I'm OK" record, or a timed-out SOS while paused.
    if (_repository.isLoaded && BackgroundFallService.isSupported) {
      await _reloadRepositoryWithBackgroundSync();
    }
    if (!mounted) return;
    await _refreshForClock();
    if (!mounted) return;
    _syncLocationTracking();
    _syncFallDetection();
    if (_backgroundFallActive) {
      unawaited(BackgroundFallService.refreshBackgroundLocation());
    }
    _syncNotifications();
    _resumeOpenSosDelivery();
    if (_pendingNotificationTap == null && !_handlingNotificationTap) {
      await _syncPendingBackgroundFallState();
    }
  }

  void _syncFallDetection() {
    if (!mounted || !_repository.isLoaded) return;
    if (_repository.selectedRole != AppRole.elder) {
      _fallDetectionAttempted = false;
      _backgroundFallAttempted = false;
      unawaited(_stopFallDetection());
      unawaited(_stopBackgroundFallService());
      return;
    }

    if (BackgroundFallService.isSupported) {
      _backgroundFallStopSynced = false;
      _askElderPermissions();
      if (!_backgroundFallActive && !_backgroundFallAttempted) {
        _backgroundFallAttempted = true;
        unawaited(_startBackgroundFallService());
      }
      return;
    }

    if (_appPaused) {
      _fallDetectionAttempted = false;
      unawaited(_stopFallDetection());
      return;
    }

    if (_fallDetectionActive || _fallDetectionAttempted) return;
    _fallDetectionAttempted = true;
    unawaited(_startFallDetection());
  }

  Future<void> _startBackgroundFallService() async {
    final seq = ++_backgroundFallStartSeq;
    final started = await BackgroundFallService.start();
    if (!mounted) return;
    if (_repository.selectedRole != AppRole.elder) {
      if (started) unawaited(BackgroundFallService.stop());
      _backgroundFallActive = false;
      return;
    }
    if (seq != _backgroundFallStartSeq) return;
    _backgroundFallActive = started;
    if (started) {
      // Background service runs FallDetector; pause the duplicate in-app one.
      unawaited(_stopFallDetection());
    } else if (!_appPaused &&
        !_fallDetectionActive &&
        !_fallDetectionAttempted) {
      // Fallback to in-app fall detection if Android prevented FGS start.
      _fallDetectionAttempted = true;
      unawaited(_startFallDetection());
    }
  }

  Future<void> _stopBackgroundFallService({bool force = false}) async {
    _backgroundFallStartSeq++;
    final wasActive = _backgroundFallActive;
    _backgroundFallActive = false;
    if (!BackgroundFallService.isSupported) return;
    if (!force && !wasActive && _backgroundFallStopSynced) return;
    _backgroundFallStopSynced = true;
    await BackgroundFallService.stop();
  }

  void _onBackgroundFallEvent(BackgroundFallEvent event) {
    if (!mounted || !_repository.isLoaded) return;
    switch (event.type) {
      case BackgroundFallEventType.fallDetectedForeground:
        _handleFallDetected();
      case BackgroundFallEventType.fallSosSent:
        unawaited(_handleBackgroundSosSent(event.alertId));
      case BackgroundFallEventType.locationUpdated:
        unawaited(_reloadRepositoryWithBackgroundSync());
    }
  }

  Future<void> _handleBackgroundSosSent(String? alertId) async {
    await _reloadRepositoryWithBackgroundSync(notifiedEmergencyId: alertId);
    if (!mounted || _repository.selectedRole != AppRole.elder) return;
    final pendingId = await BackgroundFallService.takePendingSosAlertId();
    final targetId = alertId ?? pendingId;
    final alert = targetId == null
        ? _repository.activeEmergencyAlert
        : _repository.alerts.where((a) => a.id == targetId).firstOrNull ??
              _repository.activeEmergencyAlert;
    if (alert != null && alert.isActive && !_sosScreenOpen) {
      await _openSosScreen(alert);
    }
  }

  /// E2 opened by the background service: opening it stops the service's own
  /// voice and vibration. Early in the countdown E2 says them again, because
  /// Grandpa has hardly heard them; later the time is left for the answer.
  static bool _shouldRepeatFallAlerts(int secondsRemaining) =>
      secondsRemaining >= 15;

  Future<void> _syncPendingBackgroundFallState() async {
    if (!mounted ||
        !_startupReady ||
        !_repository.isLoaded ||
        _handlingNotificationTap ||
        _pendingNotificationTap != null ||
        _repository.selectedRole != AppRole.elder) {
      return;
    }
    final activeFall = await BackgroundFallService.readActiveFallCheck();
    if (!mounted ||
        _handlingNotificationTap ||
        _pendingNotificationTap != null) {
      return;
    }
    if (activeFall != null) {
      final remaining = activeFall.secondsRemainingAt(_clock());
      if (remaining > 0 && !_fallCheckOpen && !_sosScreenOpen) {
        await BackgroundFallService.handOffToUi(activeFall.fallId);
        if (!mounted) return;
        await _openSafetyFlow(
          checkForFall: true,
          initialSecondsRemaining: remaining,
          playInitialAlerts: _shouldRepeatFallAlerts(remaining),
          backgroundFallId: activeFall.fallId,
        );
        return;
      }
    }

    final pendingSosId = await BackgroundFallService.takePendingSosAlertId();
    if (!mounted || pendingSosId == null) return;
    final alert =
        _repository.alerts.where((a) => a.id == pendingSosId).firstOrNull ??
        _repository.activeEmergencyAlert;
    if (alert != null && alert.isActive && !_sosScreenOpen) {
      await _openSosScreen(alert);
    }
  }

  void _markAsked(_Permission permission) {
    _askedPermissions.add(permission.name);
    unawaited(BackgroundFallService.saveAskedPermissions(_askedPermissions));
  }

  /// Permission questions appear only on the home screen of [role], so they
  /// never cover a fall check, an SOS, a reminder or each other.
  bool _canAskPermission(AppRole role) =>
      mounted &&
      _repository.selectedRole == role &&
      !_fallCheckOpen &&
      !_sosScreenOpen &&
      !_handlingNotificationTap &&
      _navigatorKey.currentState?.canPop() == false;

  void _askElderPermissions() {
    if (_elderPermissionsQueued) return;
    _elderPermissionsQueued = true;
    _enqueuePermission(() async {
      // An interrupted round continues at the next update of the home screen.
      _elderPermissionsQueued = await _runElderPermissionFlow();
    });
  }

  /// Grandpa's permissions, one after the other. The location permission
  /// itself is asked first, by [_syncLocationTracking]. Returns `false` when
  /// something more important (for example a fall check) interrupted it.
  Future<bool> _runElderPermissionFlow() async {
    return await _askPermissionOnce(
          _Permission.notifications,
          role: AppRole.elder,
          isAllowed: GranPalNotifications.areNotificationsEnabled,
          title: 'Allow GranPal notifications?',
          message:
              'GranPal uses notifications for medication reminders, fall safety '
              'checks, and keeping fall detection active outside the app.',
          confirmLabel: 'Continue',
          request: () async {
            final granted = await GranPalNotifications.requestPermission();
            if (granted &&
                mounted &&
                _repository.selectedRole == AppRole.elder) {
              // Refresh the running foreground service notification so Android
              // 13+ displays "GranPal is watching for falls" right away.
              unawaited(BackgroundFallService.start());
            }
          },
        ) &&
        // Android 14+, in Settings.
        await _askPermissionOnce(
          _Permission.fullScreenAlerts,
          role: AppRole.elder,
          isAllowed: GranPalNotifications.canUseFullScreenIntent,
          title: 'Allow full-screen safety alerts?',
          message:
              'So GranPal can open “Are you okay?” over the lock screen or '
              'other apps if a fall is detected.',
          confirmLabel: 'Open Settings',
          request: GranPalNotifications.requestFullScreenIntentPermission,
        ) &&
        // Android 11+ offers "Allow all the time" only after "While using the
        // app" was granted.
        await _askPermissionOnce(
          _Permission.locationAllTheTime,
          role: AppRole.elder,
          isAllowed: () async =>
              await BackgroundFallService.checkLocationAccess() !=
              BackgroundLocationAccess.whileInUse,
          title: 'Allow location all the time?',
          message:
              'So GranPal can share your current place if a fall happens while '
              'the screen is off or another app is open. Choose “Allow all the '
              'time” on the next screen.',
          confirmLabel: 'Open Settings',
          request: () async {
            final updated = await BackgroundFallService.requestAlwaysLocation();
            if (updated == BackgroundLocationAccess.always && mounted) {
              unawaited(BackgroundFallService.refreshBackgroundLocation());
            }
          },
        ) &&
        await _askPermissionOnce(
          _Permission.microphone,
          role: AppRole.elder,
          isAllowed: SpeechRecognition.hasPermission,
          title: 'Allow the microphone?',
          message:
              'So you can answer GranPal by voice, for example “I’m OK” or '
              '“Help” after a fall. The buttons always work too.',
          confirmLabel: 'Continue',
          request: SpeechRecognition.requestPermission,
        );
  }

  /// Explains [permission] in GranPal's own words and then runs [request].
  ///
  /// Does nothing when the permission is already allowed or was asked before.
  /// Returns `false` only when the question could not be shown or was closed
  /// before an answer; it then counts as not asked.
  Future<bool> _askPermissionOnce(
    _Permission permission, {
    required AppRole role,
    required Future<bool> Function() isAllowed,
    required String title,
    required String message,
    required String confirmLabel,
    required Future<void> Function() request,
  }) async {
    if (_askedPermissions.contains(permission.name) || await isAllowed()) {
      return true;
    }
    final overlayContext = _navigatorKey.currentState?.overlay?.context;
    if (overlayContext == null ||
        !overlayContext.mounted ||
        !_canAskPermission(role)) {
      return false;
    }

    final answer = await showDialog<bool>(
      context: overlayContext,
      builder: (_) => GranPalActionDialog<bool>(
        title: title,
        message: message,
        elderSized: role == AppRole.elder,
        choices: [
          (label: confirmLabel, value: true),
          (label: 'Not now', value: false),
        ],
      ),
    );
    // No answer: a tap outside or Android Back means "Not now". An SOS or a
    // tapped notification also closes the question (and may change the role);
    // then it was not answered.
    if (answer == null && !_canAskPermission(role)) return false;

    _markAsked(permission);
    if (answer == true) await request();
    return true;
  }

  Future<void> _startFallDetection() async {
    final seq = ++_fallDetectionStartSeq;
    final started = await FallDetectionService.start(
      onFallDetected: _handleFallDetected,
    );
    if (!mounted) {
      if (started) unawaited(FallDetectionService.stop());
      return;
    }
    if (_appPaused || _repository.selectedRole != AppRole.elder) {
      if (started) unawaited(FallDetectionService.stop());
      _fallDetectionActive = false;
      return;
    }
    if (seq != _fallDetectionStartSeq) return;
    _fallDetectionActive = started;
  }

  Future<void> _stopFallDetection() async {
    _fallDetectionStartSeq++;
    final wasActive = _fallDetectionActive;
    _fallDetectionActive = false;
    if (wasActive) {
      await FallDetectionService.stop();
    }
  }

  void _handleFallDetected() {
    if (!mounted ||
        _appPaused ||
        !_repository.isLoaded ||
        _repository.selectedRole != AppRole.elder) {
      return;
    }
    unawaited(_openSafetyFlow(checkForFall: true));
  }

  void _syncLocationTracking() {
    if (!mounted || !_repository.isLoaded) return;
    final role = _repository.selectedRole;
    final sharing = _repository.activeElder.isLocationSharingEnabled;
    if (_appPaused || role == null || !sharing) {
      if (role == null) {
        _lastRawLocationFix = null;
      }
      _locationAttemptedRole = null;
      unawaited(_stopLocationTracking());
      return;
    }

    if (_locationTrackingActive && _locationTrackingRole == role) return;
    if (_locationAttemptedRole == role) return;

    // Added to the set at once, so it is queued only one time, and saved
    // after Grandpa has answered.
    final requestPermission =
        role == AppRole.elder &&
        _askedPermissions.add(_Permission.location.name);
    _locationAttemptedRole = role;
    if (_locationTrackingActive && !requestPermission) {
      _locationTrackingRole = role;
      return;
    }
    if (requestPermission) {
      _enqueuePermission(() async {
        await _startLocationTracking(role, true);
        _markAsked(_Permission.location);
      });
    } else {
      unawaited(_startLocationTracking(role, false));
    }
  }

  Future<void> _startLocationTracking(
    AppRole role,
    bool requestPermission,
  ) async {
    final started = await ElderLocationService.start(
      requestPermission: requestPermission,
      onLocation: _handleLocationFix,
    );
    if (!mounted) {
      if (started) unawaited(ElderLocationService.stop());
      return;
    }
    if (_appPaused ||
        _repository.selectedRole != role ||
        !_repository.activeElder.isLocationSharingEnabled) {
      if (started) unawaited(ElderLocationService.stop());
      _locationTrackingActive = false;
      _locationTrackingRole = null;
      return;
    }
    _locationTrackingActive = started;
    _locationTrackingRole = started ? role : null;
  }

  Future<void> _stopLocationTracking() async {
    final wasActive = _locationTrackingActive || _locationTrackingRole != null;
    _locationTrackingActive = false;
    _locationTrackingRole = null;
    if (wasActive) {
      await ElderLocationService.stop();
    }
  }

  void _handleLocationFix(ElderLocationFix fix) {
    if (!mounted || _appPaused || !_repository.isLoaded) return;
    final role = _repository.selectedRole;
    if (role == null || !_repository.activeElder.isLocationSharingEnabled) {
      return;
    }
    final coords = (fix.latitude, fix.longitude);
    if (role == AppRole.caregiver && _lastRawLocationFix == null) {
      // Opening Caregiver directly keeps seeded Athens demo data until the
      // coordinates actually move (for example in the emulator Location panel).
      _lastRawLocationFix = coords;
      return;
    }
    if (_lastRawLocationFix == coords) return;
    _lastRawLocationFix = coords;
    unawaited(
      _saveElderLocation(
        LocationSnapshot(
          label: fix.label,
          latitude: fix.latitude,
          longitude: fix.longitude,
          updatedAt: _clock(),
        ),
      ),
    );
  }

  void _enqueuePermission(Future<void> Function() task) {
    _permissionQueue = _permissionQueue
        .catchError((Object _) {})
        .then((_) => mounted ? task() : Future<void>.value());
  }

  String _suggestionKey(ReminderTimeSuggestion suggestion) {
    final med = _repository.medications
        .where((item) => item.id == suggestion.medicationId)
        .firstOrNull;
    final decisionEpoch = med?.suggestionDecisionDay ?? 0;
    return '${suggestion.medicationId}:$decisionEpoch:'
        '${suggestion.suggestedHour}:${suggestion.suggestedMinute}';
  }

  void _snapshotNotificationState({bool includeInitialMissedAlerts = false}) {
    _lastActiveEmergencyId = _repository.activeEmergencyAlert?.id;
    _lastReminderSuggestionsEnabled =
        _repository.settings.reminderSuggestionsEnabled;
    _knownMissedAlertIds
      ..clear()
      ..addAll(
        _repository.activeElderAlerts
            .where((alert) => alert.type == AlertType.missedMedication)
            .map((alert) => alert.id),
      );
    if (includeInitialMissedAlerts) {
      for (final alert in _repository.initialMissedDoseAlerts) {
        _knownMissedAlertIds.remove(alert.id);
      }
    }
    _knownSuggestionKeys = _repository.reminderSuggestions
        .map(_suggestionKey)
        .toSet();
    _notifiedSuggestionKeys.clear();
    _lastSuggestionDecisions = {
      for (final med in _repository.medications) med.id: med.suggestionDecision,
    };
    _notificationsSnapshotReady = true;
  }

  void _maybeRequestNotificationPermission(AppRole role) {
    // With background fall detection, Grandpa's own questions include it.
    if (role == AppRole.elder && BackgroundFallService.isSupported) return;
    if (_notificationPermissionQueued ||
        _askedPermissions.contains(_Permission.notifications.name)) {
      return;
    }
    _notificationPermissionQueued = true;
    _enqueuePermission(() async {
      if (BackgroundFallService.isSupported) {
        await _askPermissionOnce(
          _Permission.notifications,
          role: role,
          isAllowed: GranPalNotifications.areNotificationsEnabled,
          title: 'Allow GranPal notifications?',
          message:
              'GranPal uses notifications to alert you about falls, SOS '
              'emergencies, missed medications, and reminder suggestions.',
          confirmLabel: 'Continue',
          request: GranPalNotifications.requestPermission,
        );
      } else {
        _markAsked(_Permission.notifications);
        await GranPalNotifications.requestPermission();
      }
      _notificationPermissionQueued = false;
    });
  }

  void _syncNotifications() {
    if (!mounted || !_repository.isLoaded || !_notificationsSnapshotReady) {
      return;
    }

    if (_repository.selectedRole case final role?) {
      _maybeRequestNotificationPermission(role);
      final elderId = _repository.activeElder.id;
      final elderMedications = _repository.medications.where(
        (medication) => medication.elderId == elderId,
      );
      unawaited(
        GranPalNotifications.syncMedicationReminders(
          elderMedications,
          now: _repository.now,
        ),
      );
    }

    final activeEmergency = _repository.activeEmergencyAlert;
    if (activeEmergency != null) {
      if (activeEmergency.id != _lastActiveEmergencyId) {
        _lastActiveEmergencyId = activeEmergency.id;
        unawaited(GranPalNotifications.showEmergencyAlert(activeEmergency));
      }
    } else if (_lastActiveEmergencyId != null) {
      final previousId = _lastActiveEmergencyId!;
      _lastActiveEmergencyId = null;
      final previous = _repository.alerts
          .where((alert) => alert.id == previousId)
          .firstOrNull;
      if (previous != null &&
          (previous.type == AlertType.sosCancelled ||
              previous.type == AlertType.fallCancelled)) {
        unawaited(
          GranPalNotifications.showEmergencyCancelled(
            previous,
            elderName: _repository.activeElder.name,
          ),
        );
      }
    }

    for (final alert in _repository.activeElderAlerts) {
      if (alert.type != AlertType.missedMedication) continue;
      if (!_knownMissedAlertIds.add(alert.id)) continue;
      if (_repository.settings.missedMedicationAlertsEnabled) {
        unawaited(GranPalNotifications.showMissedMedicationAlert(alert));
      }
    }

    for (final med in _repository.medications) {
      final previousDecision = _lastSuggestionDecisions[med.id];
      if (previousDecision == ReminderSuggestionDecision.none &&
          med.suggestionDecision != ReminderSuggestionDecision.none) {
        unawaited(GranPalNotifications.cancelReminderSuggestion(med.id));
      }
    }
    _lastSuggestionDecisions = {
      for (final med in _repository.medications) med.id: med.suggestionDecision,
    };

    final suggestionsEnabled = _repository.settings.reminderSuggestionsEnabled;
    if (!suggestionsEnabled) {
      // Keep _knownSuggestionKeys intact while disabled so toggling C9
      // OFF -> ON does not re-notify an already-known suggestion.
      _lastReminderSuggestionsEnabled = false;
    } else {
      final suggestions = _repository.reminderSuggestions;
      final currentSuggestionKeys = suggestions.map(_suggestionKey).toSet();
      if (!_lastReminderSuggestionsEnabled) {
        // Just turned back ON in C9: re-baseline without firing a surprise alert.
        _lastReminderSuggestionsEnabled = true;
        _knownSuggestionKeys = currentSuggestionKeys;
      } else {
        for (final suggestion in suggestions) {
          final key = _suggestionKey(suggestion);
          if (!_knownSuggestionKeys.contains(key) &&
              _notifiedSuggestionKeys.add(key)) {
            unawaited(GranPalNotifications.showReminderSuggestion(suggestion));
          }
        }
        _knownSuggestionKeys = currentSuggestionKeys;
      }
    }
  }

  void _onNotificationTap(NotificationTapTarget target) {
    _pendingNotificationTap = target;
    _drainPendingNotificationTap();
  }

  void _drainPendingNotificationTap() {
    if (!mounted ||
        !_startupReady ||
        !_repository.isLoaded ||
        _handlingNotificationTap) {
      return;
    }
    final target = _pendingNotificationTap;
    if (target == null) return;
    _pendingNotificationTap = null;
    unawaited(_handleNotificationTap(target));
  }

  Future<void> _waitForNextFrame() {
    final completer = Completer<void>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!completer.isCompleted) completer.complete();
    });
    WidgetsBinding.instance.scheduleFrame();
    return completer.future;
  }

  Future<void> _handleNotificationTap(NotificationTapTarget target) async {
    _handlingNotificationTap = true;
    try {
      await _repository.refreshForNewDay();
      if (!mounted) return;
      final navigator = _navigatorKey.currentState;
      if (navigator == null) return;
      // An open fall check is never closed by another notification.
      if (_fallCheckOpen && !target.action.isFallCheck) return;

      switch (target.action) {
        case NotificationTapAction.elderMedicationReminder:
          final medicationId = target.targetId;
          if (medicationId == null) return;
          final scheduledToday = _repository.activeMedications
              .where((medication) => medication.id == medicationId)
              .firstOrNull;
          if (scheduledToday == null ||
              scheduledToday.todayStatus == MedicationStatus.confirmed) {
            return;
          }
          if (_repository.selectedRole != AppRole.elder) {
            await _repository.selectRole(AppRole.elder);
          }
          if (!mounted) return;
          if (_openReminderMedicationId == medicationId) return;
          navigator.popUntil((route) => route.isFirst);
          await _waitForNextFrame();
          if (!mounted) return;
          final current = _repository.activeMedications
              .where((m) => m.id == medicationId)
              .firstOrNull;
          if (current != null &&
              current.todayStatus != MedicationStatus.confirmed) {
            unawaited(_pushMedicationReminder(current, isDue: true));
          }
        case NotificationTapAction.elderFallCheck:
          final fallId = target.targetId;
          if (fallId == null) return;
          if (BackgroundFallService.isSupported) {
            await _reloadRepositoryWithBackgroundSync();
          }
          if (!mounted) return;
          if (_repository.selectedRole != AppRole.elder) {
            await _repository.selectRole(AppRole.elder);
          }
          if (!mounted) return;
          // Always stop any running background countdown/alerts for this fallId.
          await BackgroundFallService.handOffToUi(fallId);
          if (!mounted) return;
          final alreadyOpenSos = _repository.activeEmergencyAlert;
          if (alreadyOpenSos != null) {
            await BackgroundFallService.takePendingSosAlertId();
            if (!mounted) return;
            navigator.popUntil((route) => route.isFirst);
            await _waitForNextFrame();
            if (!mounted) return;
            unawaited(_openSosScreen(alreadyOpenSos));
            return;
          }
          final deadlineMs = target.deadlineEpochMs;
          final remaining = deadlineMs == null
              ? GranPalDemoConstants.fallCheckCountdown.inSeconds
              : PendingBackgroundFallCheck(
                  fallId: fallId,
                  deadlineEpochMs: deadlineMs,
                ).secondsRemainingAt(_clock());
          navigator.popUntil((route) => route.isFirst);
          await _waitForNextFrame();
          if (!mounted) return;
          if (remaining <= 0) {
            AlertEvent? alert;
            if (await BackgroundFallService.claimFallResolution(fallId)) {
              alert = await _repository.triggerSos(
                type: AlertType.possibleFallNoResponse,
                alertId: backgroundFallSosAlertId(fallId),
              );
            } else {
              await _reloadRepositoryWithBackgroundSync();
              alert = _repository.activeEmergencyAlert;
            }
            if (!mounted || alert == null) return;
            _deliveries.start(alert.id);
            unawaited(_openSosScreen(alert));
          } else {
            unawaited(
              _openSafetyFlow(
                checkForFall: true,
                initialSecondsRemaining: remaining,
                playInitialAlerts: _shouldRepeatFallAlerts(remaining),
                backgroundFallId: fallId,
              ),
            );
          }
        case NotificationTapAction.elderFallCheckOk:
          final fallId = target.targetId;
          if (fallId == null) return;
          await BackgroundFallService.notifyFallResolved(
            fallId,
            needHelp: false,
          );
          if (!mounted) return;
          if (await BackgroundFallService.claimFallResolution(fallId)) {
            if (!mounted) return;
            await _repository.recordFallCheckOk(
              alertId: backgroundFallOkAlertId(fallId),
            );
          }
        case NotificationTapAction.elderFallCheckHelp:
          final fallId = target.targetId;
          if (fallId == null) return;
          await BackgroundFallService.notifyFallResolved(
            fallId,
            needHelp: true,
          );
          if (BackgroundFallService.isSupported) {
            await _reloadRepositoryWithBackgroundSync();
          }
          if (!mounted) return;
          if (_repository.selectedRole != AppRole.elder) {
            await _repository.selectRole(AppRole.elder);
          }
          if (!mounted) return;
          AlertEvent? alert = _repository.activeEmergencyAlert;
          if (alert == null &&
              await BackgroundFallService.claimFallResolution(fallId)) {
            alert = await _repository.triggerSos(
              type: AlertType.helpRequested,
              alertId: backgroundFallSosAlertId(fallId),
            );
          }
          if (!mounted) return;
          navigator.popUntil((route) => route.isFirst);
          await _waitForNextFrame();
          if (!mounted) return;
          if (alert != null) {
            _deliveries.start(alert.id);
            unawaited(_openSosScreen(alert));
          }
        case NotificationTapAction.caregiverEmergency:
          final alertId = target.targetId;
          if (alertId == null) return;
          if (BackgroundFallService.isSupported) {
            await _reloadRepositoryWithBackgroundSync(
              notifiedEmergencyId: alertId,
            );
          }
          if (!mounted) return;
          final exists = _repository.alerts.any((alert) => alert.id == alertId);
          if (!exists) return;
          if (_repository.selectedRole != AppRole.caregiver) {
            await _repository.selectRole(AppRole.caregiver);
          }
          if (!mounted) return;
          navigator.popUntil((route) => route.isFirst);
          await _waitForNextFrame();
          if (!mounted) return;
          _caregiverHomeKey.currentState?.selectDestination(
            CaregiverDestination.home,
          );
          unawaited(
            navigator.push<void>(caregiverEmergencyRoute(_repository, alertId)),
          );
        case NotificationTapAction.caregiverAlerts:
          if (BackgroundFallService.isSupported) {
            await _reloadRepositoryWithBackgroundSync();
          }
          if (!mounted) return;
          if (_repository.selectedRole != AppRole.caregiver) {
            await _repository.selectRole(AppRole.caregiver);
          }
          if (!mounted) return;
          navigator.popUntil((route) => route.isFirst);
          await _waitForNextFrame();
          if (!mounted) return;
          _caregiverHomeKey.currentState?.selectDestination(
            CaregiverDestination.home,
          );
          unawaited(
            navigator.push<void>(
              MaterialPageRoute(
                builder: (_) => CaregiverAlertsScreen(repository: _repository),
              ),
            ),
          );
        case NotificationTapAction.caregiverSuggestion:
          final medicationId = target.targetId;
          if (medicationId == null) return;
          final exists = _repository.medications.any(
            (medication) => medication.id == medicationId,
          );
          if (!exists) return;
          if (_repository.selectedRole != AppRole.caregiver) {
            await _repository.selectRole(AppRole.caregiver);
          }
          if (!mounted) return;
          navigator.popUntil((route) => route.isFirst);
          await _waitForNextFrame();
          if (!mounted) return;
          final caregiverHome = _caregiverHomeKey.currentState;
          if (caregiverHome != null) {
            unawaited(caregiverHome.openSuggestionForMedication(medicationId));
          }
      }
    } finally {
      _handlingNotificationTap = false;
      if (_pendingNotificationTap != null) {
        _drainPendingNotificationTap();
      }
    }
  }

  Future<void> _confirmDoseAndCheckSuggestion(String medicationId) async {
    await _repository.confirmDose(medicationId);
    if (!_repository.settings.reminderSuggestionsEnabled) return;
    final med = _repository.medications
        .where((item) => item.id == medicationId)
        .firstOrNull;
    final confirmedAt = med?.todayConfirmedAt;
    if (med == null || confirmedAt == null) return;
    final scheduledToday = DateTime(
      confirmedAt.year,
      confirmedAt.month,
      confirmedAt.day,
      med.scheduledHour,
      med.scheduledMinute,
    );
    // Only notify on a pre-existing (seeded) suggestion when today's
    // confirmation itself was late (>= 15 min), not after an on-time dose.
    if (confirmedAt.difference(scheduledToday).inMinutes < 15) return;
    final suggestion = _repository.reminderSuggestions
        .where((item) => item.medicationId == medicationId)
        .firstOrNull;
    if (suggestion != null &&
        _notifiedSuggestionKeys.add(_suggestionKey(suggestion))) {
      unawaited(GranPalNotifications.showReminderSuggestion(suggestion));
    }
  }

  Future<void> _saveElderLocation(LocationSnapshot snapshot) async {
    try {
      await _repository.updateActiveElderLocation(snapshot);
    } on Exception catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack, library: 'GranPal'),
      );
    }
  }

  Future<void> _refreshForClock() async {
    try {
      await _repository.refreshForClock();
    } on Exception catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack, library: 'GranPal'),
      );
    }
  }

  Future<void> _openDemoControls(BuildContext context) async {
    final role = _repository.selectedRole;
    if (role == null || ModalRoute.isCurrentOf(context) != true) return;
    final action = await showDemoControls(context, role: role);
    if (!context.mounted) return;

    try {
      switch (action) {
        case DemoAction.switchRole:
          await _repository.switchRoleKeepData();
        case DemoAction.reset:
          if (await confirmDemoReset(context) == true && context.mounted) {
            _notificationsSnapshotReady = false;
            try {
              await _stopBackgroundFallService(force: true);
              await BackgroundFallService.clearAllState();
              await GranPalNotifications.cancelAll();
              await _repository.resetDemoData();
              _elderPermissionsQueued = false;
              _notificationPermissionQueued = false;
              _askedPermissions.clear();
              await BackgroundFallService.saveAskedPermissions({});
            } finally {
              if (mounted) {
                _snapshotNotificationState();
              }
            }
          }
        case DemoAction.fall:
          await _openSafetyFlow(checkForFall: true);
        case DemoAction.medication:
          await _repository.refreshForNewDay();
          if (!context.mounted) return;
          final medication = await chooseDemoMedication(
            context,
            _repository.unconfirmedMedications,
          );
          if (medication != null && context.mounted) {
            // The demo trigger stands for the reminder going off now.
            await _openMedicationReminder(context, medication, isDue: true);
          }
        case DemoAction.caregiverAlert:
          await _repository.triggerSos(initialStatus: DeliveryStatus.delivered);
        case DemoAction.missNextDose:
          final missed = await _repository.missNextDose();
          if (missed == null && context.mounted) {
            await showDialog<bool>(
              context: context,
              builder: (_) => const GranPalActionDialog<bool>(
                title: 'No doses left to miss',
                message: 'Every scheduled dose today is already confirmed or missed.',
                choices: [(label: 'Close', value: true)],
              ),
            );
          }
        case DemoAction.designGallery:
          await Navigator.of(context).push<void>(
            MaterialPageRoute(builder: (_) => const DesignGalleryScreen()),
          );
        case null:
          break;
      }
    } on Exception {
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Could not complete the demo action'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _openSafetyFlow({
    bool checkForFall = false,
    bool viaVoice = false,
    int? initialSecondsRemaining,
    bool playInitialAlerts = true,
    String? backgroundFallId,
  }) async {
    final navigator = _navigatorKey.currentState;
    if (navigator == null || _repository.selectedRole != AppRole.elder) {
      return;
    }

    if (checkForFall) {
      if (_fallCheckOpen) return;
      _fallCheckOpen = true;
      AlertEvent? alert;
      try {
        final response = await navigator.push<FallResponse>(
          MaterialPageRoute(
            builder: (_) => FallCheckScreen(
              alertRecipients: _alertRecipients,
              voicePromptsEnabled: _repository.settings.voicePromptsEnabled,
              vibrationEnabled: _repository.settings.vibrationEnabled,
              initialSecondsRemaining: initialSecondsRemaining,
              playInitialAlerts: playInitialAlerts,
            ),
          ),
        );
        if (!mounted || response == null) return;
        if (backgroundFallId != null &&
            !await BackgroundFallService.claimFallResolution(
              backgroundFallId,
            )) {
          // If the background service already escalated at t = 0, still open E5
          // when Grandpa asked for help or timed out.
          if (response != FallResponse.okay && mounted) {
            await _reloadRepositoryWithBackgroundSync();
            alert = _repository.activeEmergencyAlert;
          }
          if (alert == null) return;
        } else if (response == FallResponse.okay) {
          await _repository.recordFallCheckOk(
            alertId: backgroundFallId == null
                ? null
                : backgroundFallOkAlertId(backgroundFallId),
          );
          return;
        } else {
          alert = await _repository.triggerSos(
            type: response == FallResponse.timedOut
                ? AlertType.possibleFallNoResponse
                : AlertType.helpRequested,
            alertId: backgroundFallId == null
                ? null
                : backgroundFallSosAlertId(backgroundFallId),
          );
        }
        if (!mounted) return;
        // Receipts keep advancing after E5 is closed with Android Back.
        _deliveries.start(alert.id);
      } on Exception {
        await _showSaveAlertError();
        return;
      } finally {
        _fallCheckOpen = false;
        FallDetectionService.resetDetector();
        unawaited(BackgroundFallService.resetDetector());
      }

      if (!mounted || _repository.selectedRole != AppRole.elder) return;
      if (_sosScreenOpen) {
        final sosRoute = _sosRoute;
        if (sosRoute != null && sosRoute.isActive) {
          _navigatorKey.currentState?.popUntil(
            (route) => route == sosRoute || route.isFirst,
          );
        }
        return;
      }
      await _openSosScreen(alert);
      return;
    }

    if (_sosScreenOpen || _fallCheckOpen) return;
    await _openSosScreen(null, viaVoice: viaVoice);
  }

  Future<void> _openSosScreen(
    AlertEvent? alert, {
    bool viaVoice = false,
  }) async {
    final navigator = _navigatorKey.currentState;
    if (navigator == null ||
        _sosScreenOpen ||
        _repository.selectedRole != AppRole.elder) {
      return;
    }

    _sosScreenOpen = true;
    try {
      final currentAlert =
          alert ??
          _repository.activeEmergencyAlert ??
          await _repository.triggerSos(viaVoice: viaVoice);
      if (!mounted) return;
      // Receipts keep advancing after E5 is closed with Android Back.
      _deliveries.start(currentAlert.id);
      final route = MaterialPageRoute<void>(
        builder: (_) => SosSentScreen(
          repository: _repository,
          deliveries: _deliveries,
          alert: currentAlert,
          onCallContact: _callFamily,
        ),
      );
      _sosRoute = route;
      await navigator.pushAndRemoveUntil<void>(route, (r) => r.isFirst);
    } on Exception {
      await _showSaveAlertError();
    } finally {
      _sosRoute = null;
      _sosScreenOpen = false;
    }
  }

  Future<void> _showSaveAlertError() async {
    final overlayContext = _navigatorKey.currentState?.overlay?.context;
    if (!mounted || overlayContext == null || !overlayContext.mounted) return;
    await showDialog<bool>(
      context: overlayContext,
      builder: (_) => const GranPalActionDialog(
        title: 'Could not send the alert. Try again.',
        elderSized: true,
        choices: [(label: 'Close', value: true)],
      ),
    );
  }

  /// "Maria and Nikos", or `null` when no caregiver is connected yet.
  String? get _alertRecipients =>
      _repository.activeElderCaregivers.any((c) => !c.isPendingInvitation)
      ? _repository.activeCaregiversSummary
      : null;

  /// E4. From E1 a dose that is not due yet opens as an early reminder:
  /// Grandpa may confirm it now, and "Remind me at 14:00" saves nothing, so
  /// the caregiver keeps seeing Upcoming instead of Pending.
  Future<void> _openMedicationReminder(
    BuildContext context,
    Medication medication, {
    bool? isDue,
  }) async {
    if (ModalRoute.isCurrentOf(context) != true) return;
    final due = isDue ?? medication.isDueAt(_repository.now);
    await _pushMedicationReminder(medication, isDue: due);
  }

  Future<void> _pushMedicationReminder(
    Medication medication, {
    required bool isDue,
  }) async {
    final navigator = _navigatorKey.currentState;
    if (navigator == null || _openReminderMedicationId == medication.id) return;
    _openReminderMedicationId = medication.id;
    try {
      await navigator.push<void>(
        MaterialPageRoute(
          builder: (_) => MedicationReminderScreen(
            medication: medication,
            isDue: isDue,
            voicePromptsEnabled: _repository.settings.voicePromptsEnabled,
            vibrationEnabled: _repository.settings.vibrationEnabled,
            onConfirm: () => _confirmDoseAndCheckSuggestion(medication.id),
            onLater: isDue
                ? () => _repository.snoozeMedication(medication.id)
                : () async {},
          ),
        ),
      );
    } finally {
      if (_openReminderMedicationId == medication.id) {
        _openReminderMedicationId = null;
      }
    }
  }

  Future<void> _openVoiceAssistant(BuildContext context) async {
    if (ModalRoute.isCurrentOf(context) != true ||
        _repository.selectedRole != AppRole.elder) {
      return;
    }
    final outcome = await Navigator.of(context).push<VoiceAssistantOutcome>(
      MaterialPageRoute(
        builder: (_) => VoiceAssistantScreen(
          repository: _repository,
          onCallFamily: _callFamily,
        ),
      ),
    );
    if (!mounted || outcome != VoiceAssistantOutcome.sendSos) return;
    await _openSafetyFlow(viaVoice: true);
  }

  Future<void> _callFamily(BuildContext context, Caregiver caregiver) async {
    final number = caregiver.phoneNumber;
    if (number != null) {
      await openContactDialer(context, caregiver.name, number);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      navigatorObservers: [granPalRouteObserver],
      title: 'GranPal',
      debugShowCheckedModeBanner: false,
      theme: GranPalTheme.light(),
      builder: (context, child) => GranPalScreenFit(child: child!),
      home: FutureBuilder<void>(
        future: _loaded,
        builder: (context, snapshot) {
          // Checked first: a new try still holds the last error meanwhile.
          if (snapshot.connectionState != ConnectionState.done) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          if (snapshot.hasError) {
            return Scaffold(
              body: SafeArea(
                child: GranPalActionsLayout(
                  centerContent: true,
                  content: const [
                    Text(
                      'Could not open GranPal.',
                      textAlign: TextAlign.center,
                      style: GranPalTextStyles.headline,
                    ),
                  ],
                  actions: [
                    GranPalActionButton(
                      label: 'Try again',
                      size: ActionButtonSize.large,
                      onPressed: () => setState(() {
                        // It may fail again before this page is rebuilt.
                        _loaded = _initializeApp()..ignore();
                      }),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListenableBuilder(
            listenable: _repository,
            builder: (context, _) => switch (_repository.selectedRole) {
              null => RoleSelectionScreen(
                onRoleSelected: _repository.selectRole,
              ),
              AppRole.caregiver => CaregiverHomeScreen(
                key: _caregiverHomeKey,
                repository: _repository,
                onOpenDemoControls: () => _openDemoControls(context),
              ),
              AppRole.elder => ElderHomeScreen(
                repository: _repository,
                onOpenDemoControls: () => _openDemoControls(context),
                onOpenReminder: (medication) =>
                    _openMedicationReminder(context, medication),
                onCallFamily: (caregiver) => _callFamily(context, caregiver),
                onStartSos: () => _openSafetyFlow(),
                onOpenVoiceAssistant: () => _openVoiceAssistant(context),
              ),
            },
          );
        },
      ),
    );
  }
}

/// Android permissions GranPal asks for, in the order Grandpa sees them.
enum _Permission {
  location,
  notifications,
  fullScreenAlerts,
  locationAllTheTime,
  microphone,
}

@Preview(name: 'GranPal app', group: 'App', size: Size(412, 917))
Widget granPalAppPreview() => const GranPalApp();
