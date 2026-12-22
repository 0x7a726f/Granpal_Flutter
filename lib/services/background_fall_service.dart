import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show WidgetsFlutterBinding;
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    show NotificationResponse;
import 'package:geolocator/geolocator.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../data/data.dart';
import '../data/repositories/sqflite_granpal_database.dart';
import '../screens/elder/fall_check_screen.dart';
import '../theme/granpal_colors.dart';
import '../widgets/molecules/granpal_countdown.dart';
import 'elder_location_service.dart';
import 'fall_detector.dart';
import 'granpal_notifications.dart';
import 'text_to_speech.dart';
import 'vibration.dart';

/// Current Android location permission level relevant to background GPS.
enum BackgroundLocationAccess { denied, whileInUse, always }

/// An in-progress background fall check that can be handed off to E2.
class PendingBackgroundFallCheck {
  const PendingBackgroundFallCheck({
    required this.fallId,
    required this.deadlineEpochMs,
  });

  final String fallId;
  final int deadlineEpochMs;

  /// Remaining whole seconds clamped to `1..20`, or `0` if already expired.
  int secondsRemainingAt(DateTime now) {
    final diffMs = deadlineEpochMs - now.millisecondsSinceEpoch;
    if (diffMs <= 0) return 0;
    final seconds = (diffMs / 1000).ceil();
    return seconds.clamp(1, GranPalDemoConstants.fallCheckCountdown.inSeconds);
  }
}

/// Deterministic alert IDs for a given background fall so SQLite's PRIMARY KEY
/// guarantees cross-isolate idempotency even under concurrent resolution.
String backgroundFallOkAlertId(String fallId) => 'alert_fall_ok_$fallId';
String backgroundFallSosAlertId(String fallId) => 'alert_fall_sos_$fallId';

/// Shared keys stored via `FlutterForegroundTask.saveData` (`SharedPreferences`)
/// so the foreground service isolate, background notification action isolate,
/// and main UI isolate stay synchronized without duplicate alerts.
abstract final class _BackgroundFallKeys {
  static const activeFallId = 'granpal_active_fall_id';
  static const activeFallDeadlineMs = 'granpal_active_fall_deadline_ms';
  static const fallAction = 'granpal_fall_action';
  static const resolvedFallId = 'granpal_resolved_fall_id';
  static const pendingSosAlertId = 'granpal_pending_sos_alert_id';
  static const notifiedEmergencyAlertId = 'granpal_notified_emergency_alert_id';

  /// Whether GranPal is open on screen. Not part of [all]: stopping the
  /// service or resetting the demo does not close the app, and a service that
  /// believes the app is closed would not open E2 for a real fall.
  static const uiResumed = 'granpal_ui_resumed';

  /// Permissions GranPal has already asked for. Not part of [all]: only Reset
  /// demo data forgets them.
  static const askedPermissions = 'granpal_asked_permissions';

  /// Everything about falls, cleared when the service stops.
  static const all = [
    activeFallId,
    activeFallDeadlineMs,
    fallAction,
    resolvedFallId,
    pendingSosAlertId,
    notifiedEmergencyAlertId,
  ];
}

/// Top-level entrypoint invoked by `flutter_foreground_task` inside Android's
/// background foreground-service isolate.
@pragma('vm:entry-point')
void granpalBackgroundFallStartCallback() {
  FlutterForegroundTask.setTaskHandler(GranPalFallTaskHandler());
}

/// Top-level entrypoint invoked by `flutter_local_notifications` when Grandpa
/// taps **I’m OK** directly on the unlocked fall-check banner while GranPal is
/// closed or in another app (`showsUserInterface: false`).
@pragma('vm:entry-point')
Future<void> granpalBackgroundNotificationResponse(
  NotificationResponse response,
) async {
  WidgetsFlutterBinding.ensureInitialized();
  final target = NotificationTapTarget.fromResponse(
    payload: response.payload,
    actionId: response.actionId,
  );
  if (target == null) return;
  if (target.action == NotificationTapAction.elderFallCheckOk) {
    final fallId = target.targetId;
    if (fallId != null && fallId.isNotEmpty) {
      await BackgroundFallService.handleBannerOkayAction(fallId);
    }
  }
}

/// Pure-Dart 20-second background fall safety-check controller.
///
/// Runs inside [GranPalFallTaskHandler] on Android and is directly unit-tested
/// with fake clocks and repositories in `test/stage10_background_fall_test.dart`.
class BackgroundFallCountdownController {
  BackgroundFallCountdownController({
    required this.openRepository,
    required this.readExternalAction,
    required this.saveActiveFall,
    required this.clearActiveFall,
    required this.claimResolution,
    required this.savePendingSosAlertId,
    this.saveNotifiedEmergencyAlertId,
    this.fetchFreshLocation,
    this.onWakeScreen,
    this.onSosSent,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Future<GranPalRepository> Function() openRepository;
  final Future<String?> Function() readExternalAction;
  final Future<void> Function(String fallId, int deadlineEpochMs)
  saveActiveFall;
  final Future<void> Function() clearActiveFall;
  final Future<bool> Function(String fallId) claimResolution;
  final Future<void> Function(String alertId) savePendingSosAlertId;
  final Future<void> Function(String alertId)? saveNotifiedEmergencyAlertId;
  final Future<ElderLocationFix?> Function()? fetchFreshLocation;
  final VoidCallback? onWakeScreen;
  final void Function(String alertId)? onSosSent;
  final DateTime Function() _clock;

  static const wakeScreenDelay = Duration(seconds: 1);

  Timer? _timer;
  Timer? _wakeTimer;
  String? _activeFallId;
  int _sessionSerial = 0;
  int _secondsRemaining = 0;
  int _deadlineEpochMs = 0;
  bool _vibrationEnabled = true;
  bool _urgentVibrationPlayed = false;
  String? _alertRecipients;
  bool _starting = false;
  bool _resolving = false;
  bool _disposed = false;

  bool get isActive => _activeFallId != null || _starting;
  String? get activeFallId => _activeFallId;
  int get secondsRemaining => _secondsRemaining;

  /// Starts a new 20-second safety check in the background service.
  Future<void> startFallCheck({required String fallId}) async {
    if (_disposed || _starting || _activeFallId != null || _resolving) return;
    _starting = true;
    final serial = ++_sessionSerial;

    try {
      final repo = await openRepository();
      if (_disposed || serial != _sessionSerial) return;
      if (repo.selectedRole != AppRole.elder) return;
      // Only one emergency at a time: ignore new background falls while an SOS
      // is already active.
      if (repo.activeEmergencyAlert != null) return;

      final totalSeconds = GranPalDemoConstants.fallCheckCountdown.inSeconds;
      final now = _clock();
      final deadlineMs = now.millisecondsSinceEpoch + totalSeconds * 1000;

      _activeFallId = fallId;
      _secondsRemaining = totalSeconds;
      _deadlineEpochMs = deadlineMs;
      _vibrationEnabled = repo.settings.vibrationEnabled;
      _urgentVibrationPlayed = false;
      _alertRecipients =
          repo.activeElderCaregivers.any((c) => !c.isPendingInvitation)
          ? repo.activeCaregiversSummary
          : null;

      await saveActiveFall(fallId, deadlineMs);
      if (_disposed || serial != _sessionSerial || _activeFallId != fallId) {
        return;
      }

      // Post the full-screen notification FIRST while the screen is still off
      // or locked (MainActivity sets showWhenLocked + turnScreenOn) so Android
      // does not downgrade full-screen E2 to a heads-up banner on unlocked
      // devices.
      await GranPalNotifications.showFallCheckAlert(
        fallId: fallId,
        deadlineEpochMs: deadlineMs,
        secondsLeft: totalSeconds,
        alertRecipients: _alertRecipients,
        initialAlert: true,
      );
      if (_disposed || serial != _sessionSerial || _activeFallId != fallId) {
        await GranPalNotifications.cancelFallCheckAlert();
        return;
      }

      // Light the screen a moment later, in case Android did not open E2 (for
      // example full-screen alerts are off in Settings). Doing it at once
      // makes Android think the phone is in use: it then shows only a banner.
      _wakeTimer = Timer(wakeScreenDelay, () => onWakeScreen?.call());

      if (repo.settings.voicePromptsEnabled) {
        unawaited(
          TextToSpeech.speak(FallCheckScreen.spokenPrompt, owner: this),
        );
      }
      if (_vibrationEnabled) {
        unawaited(
          GranPalVibration.vibrate(VibrationPattern.fallCheck, owner: this),
        );
      }

      _timer?.cancel();
      _timer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => unawaited(_onTick(fallId, serial)),
      );
    } finally {
      _starting = false;
    }
  }

  Future<void> _onTick(String fallId, int serial) async {
    if (_disposed ||
        serial != _sessionSerial ||
        _activeFallId != fallId ||
        _resolving) {
      return;
    }

    final external = await readExternalAction();
    if (_disposed ||
        serial != _sessionSerial ||
        _activeFallId != fallId ||
        _resolving) {
      return;
    }
    if (external == 'handoff:$fallId' || external == 'ok:$fallId') {
      // Banner "I'm OK" (handleBannerOkayAction) and UI handoff own persistence;
      // this service stops its own countdown, TTS, vibration, and notification.
      await stopForExternalResolution(fallId);
      return;
    }
    if (external == 'help:$fallId') {
      await stopForExternalResolution(fallId);
      return;
    }

    // Compute remaining seconds from the deadline clock so Doze timer jitter
    // stays aligned with E2's handoff countdown.
    final remaining = PendingBackgroundFallCheck(
      fallId: fallId,
      deadlineEpochMs: _deadlineEpochMs,
    ).secondsRemainingAt(_clock());

    if (remaining <= 0) {
      await _escalate(fallId, type: AlertType.possibleFallNoResponse);
      return;
    }

    _secondsRemaining = remaining;
    if (!_urgentVibrationPlayed &&
        remaining <= GranPalCountdown.urgentFrom &&
        _vibrationEnabled) {
      _urgentVibrationPlayed = true;
      unawaited(
        GranPalVibration.vibrate(VibrationPattern.fallCheckUrgent, owner: this),
      );
    }

    if (_disposed || serial != _sessionSerial || _activeFallId != fallId) {
      return;
    }
    await GranPalNotifications.showFallCheckAlert(
      fallId: fallId,
      deadlineEpochMs: _deadlineEpochMs,
      secondsLeft: remaining,
      alertRecipients: _alertRecipients,
      initialAlert: false,
    );
    // If cancelled while awaiting showFallCheckAlert, immediately clean up so
    // an in-flight tick can never resurrect an ongoing notification.
    if (_disposed || serial != _sessionSerial || _activeFallId != fallId) {
      await GranPalNotifications.cancelFallCheckAlert();
    }
  }

  /// Stops the background countdown, TTS, vibration, and notification when the
  /// UI or background notification action takes over or resolves [fallId].
  Future<void> stopForExternalResolution(String fallId) async {
    if (_activeFallId != null && _activeFallId != fallId) return;
    _sessionSerial++;
    _stopLocalAlerts();
    await clearActiveFall();
    await GranPalNotifications.cancelFallCheckAlert();
  }

  /// Resolves the background fall check as **I’m OK** (idempotent per [fallId]).
  Future<void> resolveOk(String fallId) async {
    if (_resolving) return;
    _resolving = true;
    _sessionSerial++;
    try {
      _stopLocalAlerts();
      await clearActiveFall();
      await GranPalNotifications.cancelFallCheckAlert();
      if (!await claimResolution(fallId)) return;
      final repo = await openRepository();
      await repo.recordFallCheckOk(alertId: backgroundFallOkAlertId(fallId));
    } finally {
      _resolving = false;
    }
  }

  /// Resolves the background fall check as **I need help** (idempotent per [fallId]).
  Future<AlertEvent?> resolveHelp(String fallId) =>
      _escalate(fallId, type: AlertType.helpRequested);

  Future<AlertEvent?> _escalate(
    String fallId, {
    required AlertType type,
  }) async {
    if (_resolving) return null;
    _resolving = true;
    _sessionSerial++;
    try {
      _stopLocalAlerts();
      await clearActiveFall();
      await GranPalNotifications.cancelFallCheckAlert();

      // One final check in case the UI handed off or resolved right at t = 0.
      if (type == AlertType.possibleFallNoResponse) {
        final external = await readExternalAction();
        if (external == 'handoff:$fallId' ||
            external == 'ok:$fallId' ||
            external == 'help:$fallId') {
          return null;
        }
      }
      if (!await claimResolution(fallId)) return null;

      final repo = await openRepository();
      if (repo.activeEmergencyAlert != null) return repo.activeEmergencyAlert;

      if (repo.activeElder.isLocationSharingEnabled &&
          fetchFreshLocation != null) {
        final fix = await fetchFreshLocation!();
        if (fix != null) {
          await repo.updateActiveElderLocation(
            LocationSnapshot(
              label: fix.label,
              latitude: fix.latitude,
              longitude: fix.longitude,
              updatedAt: _clock(),
            ),
          );
        }
      }

      final alert = await repo.triggerSos(
        type: type,
        alertId: backgroundFallSosAlertId(fallId),
      );
      await saveNotifiedEmergencyAlertId?.call(alert.id);
      await GranPalNotifications.showEmergencyAlert(alert);
      await savePendingSosAlertId(alert.id);
      onSosSent?.call(alert.id);
      return alert;
    } finally {
      _resolving = false;
    }
  }

  void _stopLocalAlerts() {
    _timer?.cancel();
    _timer = null;
    _wakeTimer?.cancel();
    _wakeTimer = null;
    _activeFallId = null;
    _secondsRemaining = 0;
    _deadlineEpochMs = 0;
    _urgentVibrationPlayed = false;
    unawaited(TextToSpeech.stop(owner: this));
    unawaited(GranPalVibration.cancel(owner: this));
  }

  Future<void> dispose() async {
    _disposed = true;
    _sessionSerial++;
    _stopLocalAlerts();
    await clearActiveFall();
    await GranPalNotifications.cancelFallCheckAlert();
  }
}

/// Runs inside Android's `flutter_foreground_task` background isolate while
/// Grandpa's role is active, keeping the same [FallDetector] and optional
/// background GPS alive even when another app is open, the screen is off, or
/// GranPal was swiped away from Recents.
class GranPalFallTaskHandler extends TaskHandler {
  final FallDetector _detector = FallDetector();
  final Stopwatch _sampleClock = Stopwatch()..start();

  SqfliteGranPalDatabase? _db;
  GranPalRepository? _repository;
  StreamSubscription<AccelerometerEvent>? _accelSub;
  StreamSubscription<Position>? _locationSub;
  int? _lastSentSampleMs;
  (double, double)? _lastSavedCoords;
  int _fallSerial = 0;
  bool _uiResumed = false;
  BackgroundFallCountdownController? _countdown;

  /// Reuses a single non-shared SQLite connection (`singleInstance: false`) so
  /// this isolate never cancels transactions on the main UI isolate.
  Future<GranPalRepository> _openRepository() async {
    final existing = _repository;
    if (existing != null) {
      await existing.reload();
      return existing;
    }
    // Kept even if the first try fails, so the next one reuses it.
    final db = _db ??= SqfliteGranPalDatabase(singleInstance: false);
    final repo = GranPalRepository(db);
    await repo.initialize(checkMissedDoses: false);
    return _repository = repo;
  }

  Future<ElderLocationFix?> _fetchFreshBackgroundLocation() async {
    try {
      final perm = await Geolocator.checkPermission();
      // Only query GPS from the background when "Allow all the time" is
      // granted; otherwise immediately fall back to the last saved place
      // without waiting 3 seconds.
      if (perm != LocationPermission.always) return null;
      final pos =
          await Geolocator.getCurrentPosition(
            locationSettings: AndroidSettings(
              forceLocationManager: true,
              timeLimit: const Duration(seconds: 3),
            ),
          ).catchError(
            (_) =>
                Geolocator.getLastKnownPosition(
                  forceAndroidLocationManager: true,
                ).then((last) {
                  if (last == null) throw StateError('No last known location');
                  return last;
                }),
          );
      final label = await PackageLocationEngine.placeLabel(
        pos.latitude,
        pos.longitude,
      );
      return ElderLocationFix(
        latitude: pos.latitude,
        longitude: pos.longitude,
        label: label.isEmpty
            ? ElderLocationService.formatCoordinatesLabel(
                pos.latitude,
                pos.longitude,
              )
            : label,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    _uiResumed =
        await FlutterForegroundTask.getData<bool>(
          key: _BackgroundFallKeys.uiResumed,
        ) ??
        false;

    // Only run while Grandpa's role is selected (e.g. after reboot).
    try {
      final repo = await _openRepository();
      if (repo.selectedRole != AppRole.elder) {
        await FlutterForegroundTask.stopService();
        return;
      }
    } catch (_) {
      // Continue with fall detection even if initial check hits a transient error.
    }

    await GranPalNotifications.initialize(
      onTap: (_) {},
      onBackgroundResponse: granpalBackgroundNotificationResponse,
    );

    _countdown = BackgroundFallCountdownController(
      openRepository: _openRepository,
      readExternalAction: () => FlutterForegroundTask.getData<String>(
        key: _BackgroundFallKeys.fallAction,
      ),
      saveActiveFall: (fallId, deadlineMs) async {
        await FlutterForegroundTask.saveData(
          key: _BackgroundFallKeys.activeFallId,
          value: fallId,
        );
        await FlutterForegroundTask.saveData(
          key: _BackgroundFallKeys.activeFallDeadlineMs,
          value: deadlineMs,
        );
      },
      clearActiveFall: () async {
        await FlutterForegroundTask.removeData(
          key: _BackgroundFallKeys.activeFallId,
        );
        await FlutterForegroundTask.removeData(
          key: _BackgroundFallKeys.activeFallDeadlineMs,
        );
      },
      claimResolution: BackgroundFallService.claimFallResolution,
      savePendingSosAlertId: (alertId) async {
        await FlutterForegroundTask.saveData(
          key: _BackgroundFallKeys.pendingSosAlertId,
          value: alertId,
        );
      },
      saveNotifiedEmergencyAlertId: (alertId) async {
        await FlutterForegroundTask.saveData(
          key: _BackgroundFallKeys.notifiedEmergencyAlertId,
          value: alertId,
        );
      },
      fetchFreshLocation: _fetchFreshBackgroundLocation,
      onWakeScreen: FlutterForegroundTask.wakeUpScreen,
      onSosSent: (alertId) {
        FlutterForegroundTask.sendDataToMain({
          'type': 'fall_sos_sent',
          'alertId': alertId,
        });
      },
    );

    _startAccelerometer();
    unawaited(_syncBackgroundLocationStream());
  }

  void _startAccelerometer() {
    unawaited(_accelSub?.cancel());
    _lastSentSampleMs = null;
    _accelSub =
        accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval)
            .listen((event) {
              final sample = AccelerometerSample(
                x: event.x,
                y: event.y,
                z: event.z,
                timestampMs: _sampleClock.elapsedMilliseconds,
              );
              final lastSent = _lastSentSampleMs;
              final isSpike =
                  sample.magnitude >= PackageAccelerometerEngine.spikeThreshold;
              if (!isSpike &&
                  lastSent != null &&
                  sample.timestampMs - lastSent <
                      PackageAccelerometerEngine.throttle.inMilliseconds) {
                return;
              }
              _lastSentSampleMs = sample.timestampMs;
              if (_detector.addSample(sample)) {
                unawaited(_onFallDetected());
              }
            }, onError: (Object _) {});
  }

  Future<void> _syncBackgroundLocationStream() async {
    try {
      final perm = await Geolocator.checkPermission();
      if (perm != LocationPermission.always) {
        await _locationSub?.cancel();
        _locationSub = null;
        return;
      }
      if (_locationSub != null) return;
      _locationSub =
          Geolocator.getPositionStream(
            locationSettings: AndroidSettings(
              forceLocationManager: true,
              distanceFilter: PackageLocationEngine.minimumDistanceMetres,
              intervalDuration: const Duration(seconds: 30),
            ),
          ).listen((pos) {
            unawaited(_saveBackgroundFix(pos));
          }, onError: (Object _) {});
    } catch (_) {
      // Background location is optional; SOS falls back to last saved place.
    }
  }

  Future<void> _saveBackgroundFix(Position pos) async {
    final coords = (pos.latitude, pos.longitude);
    if (_lastSavedCoords == coords) return;
    _lastSavedCoords = coords;
    try {
      final repo = await _openRepository();
      if (!repo.activeElder.isLocationSharingEnabled) return;
      final label = await PackageLocationEngine.placeLabel(
        pos.latitude,
        pos.longitude,
      );
      await repo.updateActiveElderLocation(
        LocationSnapshot(
          label: label.isEmpty
              ? ElderLocationService.formatCoordinatesLabel(
                  pos.latitude,
                  pos.longitude,
                )
              : label,
          latitude: pos.latitude,
          longitude: pos.longitude,
          updatedAt: DateTime.now(),
        ),
      );
      FlutterForegroundTask.sendDataToMain({'type': 'location_updated'});
    } catch (_) {
      // Best-effort background GPS refresh.
    }
  }

  Future<void> _onFallDetected() async {
    if (_countdown?.isActive == true) return;
    final onForeground = await FlutterForegroundTask.isAppOnForeground;
    final resumed =
        _uiResumed &&
        (await FlutterForegroundTask.getData<bool>(
              key: _BackgroundFallKeys.uiResumed,
            ) ??
            _uiResumed);
    // Only delegate directly to E2 when the UI Activity is genuinely resumed
    // (not paused with the screen turned off / locked).
    if (onForeground && resumed) {
      FlutterForegroundTask.sendDataToMain({
        'type': 'fall_detected_foreground',
      });
      return;
    }
    final fallId =
        'bgfall_${DateTime.now().millisecondsSinceEpoch}_${++_fallSerial}';
    await _countdown?.startFallCheck(fallId: fallId);
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    // Sensor and countdown timers are event-driven; nothing periodic needed.
  }

  @override
  void onReceiveData(Object data) {
    if (data is! Map) return;
    final type = data['type'];
    final fallId = data['fallId'] as String?;
    switch (type) {
      case 'handoff_to_ui':
      case 'stop_fall_alerts':
        if (fallId != null) {
          unawaited(_countdown?.stopForExternalResolution(fallId));
        }
        _detector.reset();
      case 'ui_lifecycle':
        _uiResumed = data['resumed'] == true;
      case 'reset_detector':
        _detector.reset();
      case 'refresh_background_location':
        unawaited(_syncBackgroundLocationStream());
    }
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    await _accelSub?.cancel();
    _accelSub = null;
    await _locationSub?.cancel();
    _locationSub = null;
    await _countdown?.dispose();
    _countdown = null;
    _repository?.dispose();
    _repository = null;
    await _db?.close();
    _db = null;
  }
}

/// Events sent from the background fall-detection service to the main UI.
enum BackgroundFallEventType {
  fallDetectedForeground,
  fallSosSent,
  locationUpdated,
}

class BackgroundFallEvent {
  const BackgroundFallEvent({required this.type, this.alertId});

  final BackgroundFallEventType type;
  final String? alertId;
}

/// Platform engine behind [BackgroundFallService]. Tests replace it with a fake.
abstract class BackgroundFallEngine {
  /// Whether this platform supports running the background foreground service.
  bool get isSupported;

  /// Initializes the foreground task options and registers [onEvent].
  void initialize({required void Function(BackgroundFallEvent event) onEvent});

  /// Unregisters the UI event callback when the app widget disposes.
  void dispose();

  /// Starts (or refreshes) the permanent `"GranPal is watching for falls"` service.
  /// Returns `true` when the service is running.
  Future<bool> start();

  /// Stops the foreground service (e.g. Caregiver role or demo reset).
  Future<void> stop();

  /// Returns whether the foreground service is currently running.
  Future<bool> isRunning();

  /// Returns Android's current location permission level.
  Future<BackgroundLocationAccess> checkLocationAccess();

  /// Requests Android's `"Allow all the time"` background location permission
  /// and awaits Grandpa's return from Settings.
  Future<BackgroundLocationAccess> requestAlwaysLocation();

  /// Names of the permissions GranPal has already asked for.
  Future<Set<String>> readAskedPermissions();

  /// Remembers [names] as asked, also after the app is closed.
  Future<void> saveAskedPermissions(Set<String> names);

  /// Sends a command map to the running service isolate.
  Future<void> sendCommand(Map<String, Object?> command);

  /// Records a cross-isolate action flag (survives isolate boundaries).
  Future<void> saveFallAction(String action);

  /// Syncs whether the main Flutter UI Activity is currently resumed.
  Future<void> setUiResumed(bool resumed);

  /// Clears active fall countdown keys directly in shared preferences.
  Future<void> clearActiveFall();

  /// Clears all persisted background fall-detection state (used on stop/reset).
  Future<void> clearAllState();

  /// Reads any currently active background fall countdown (if Grandpa opens
  /// GranPal while the 20 s timer is still ticking).
  Future<PendingBackgroundFallCheck?> readActiveFallCheck();

  /// Reads the ID of the emergency alert already notified by the background
  /// isolate so the main isolate does not fire a duplicate alarm on reload.
  Future<String?> readNotifiedEmergencyAlertId();

  /// Reads and clears any background-triggered SOS alert ID so E5 opens
  /// automatically the next time Grandpa opens GranPal.
  Future<String?> takePendingSosAlertId();

  /// Claims idempotent resolution for [fallId]; returns `true` the first time
  /// and `false` if [fallId] was already resolved.
  Future<bool> claimFallResolution(String fallId);
}

/// Android implementation backed by `flutter_foreground_task` and `geolocator`.
///
/// Safe no-op on the web preview and non-Android platforms.
class ForegroundTaskBackgroundFallEngine implements BackgroundFallEngine {
  static const int _serviceId = 700100;
  static const String _notificationIconMetaData =
      'com.granpal.app.NOTIFICATION_ICON';
  static const MethodChannel _permissionsChannel = MethodChannel(
    'granpal/permissions',
  );

  bool _initialized = false;
  bool _callbackRegistered = false;
  void Function(BackgroundFallEvent event)? _onEvent;

  @override
  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  void _handleTaskData(Object data) {
    if (data is! Map) return;
    final callback = _onEvent;
    if (callback == null) return;
    switch (data['type']) {
      case 'fall_detected_foreground':
        callback(
          const BackgroundFallEvent(
            type: BackgroundFallEventType.fallDetectedForeground,
          ),
        );
      case 'fall_sos_sent':
        callback(
          BackgroundFallEvent(
            type: BackgroundFallEventType.fallSosSent,
            alertId: data['alertId'] as String?,
          ),
        );
      case 'location_updated':
        callback(
          const BackgroundFallEvent(
            type: BackgroundFallEventType.locationUpdated,
          ),
        );
    }
  }

  @override
  void initialize({required void Function(BackgroundFallEvent event) onEvent}) {
    if (!isSupported) return;
    _onEvent = onEvent;
    if (!_initialized) {
      _initialized = true;
      FlutterForegroundTask.init(
        androidNotificationOptions: AndroidNotificationOptions(
          channelId: 'granpal_fall_service',
          channelName: 'Fall detection',
          channelDescription:
              'Keeps fall detection active while GranPal is in the background.',
          channelImportance: NotificationChannelImportance.LOW,
          priority: NotificationPriority.LOW,
          onlyAlertOnce: true,
          playSound: false,
          enableVibration: false,
        ),
        iosNotificationOptions: const IOSNotificationOptions(
          showNotification: false,
          playSound: false,
        ),
        foregroundTaskOptions: ForegroundTaskOptions(
          eventAction: ForegroundTaskEventAction.nothing(),
          autoRunOnBoot: true,
          autoRunOnMyPackageReplaced: true,
          allowWakeLock: true,
          allowWifiLock: false,
        ),
      );
    }
    if (!_callbackRegistered) {
      _callbackRegistered = true;
      FlutterForegroundTask.addTaskDataCallback(_handleTaskData);
    }
  }

  @override
  void dispose() {
    _onEvent = null;
    if (_callbackRegistered) {
      _callbackRegistered = false;
      FlutterForegroundTask.removeTaskDataCallback(_handleTaskData);
    }
  }

  @override
  Future<bool> start() async {
    if (!isSupported) return false;
    // Grandpa's role: the fall check must be readable over the lock screen.
    FlutterForegroundTask.setOnLockScreenVisibility(true);
    const icon = NotificationIcon(
      metaDataName: _notificationIconMetaData,
      backgroundColor: GranPalColors.actionPrimary,
    );

    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.updateService(
        notificationTitle: 'GranPal is watching for falls',
        notificationText: 'Tap to open GranPal',
        notificationIcon: icon,
      );
      FlutterForegroundTask.sendDataToTask({
        'type': 'refresh_background_location',
      });
      return true;
    }

    // Use health-only serviceType (satisfied by install-time
    // HIGH_SAMPLING_RATE_SENSORS) so boot/restart never throws SecurityException
    // if location permission is later revoked. Background GPS still works via
    // ACCESS_BACKGROUND_LOCATION when granted.
    final result = await FlutterForegroundTask.startService(
      serviceId: _serviceId,
      serviceTypes: const [ForegroundServiceTypes.health],
      notificationTitle: 'GranPal is watching for falls',
      notificationText: 'Tap to open GranPal',
      notificationIcon: icon,
      callback: granpalBackgroundFallStartCallback,
    );
    return result is ServiceRequestSuccess;
  }

  @override
  Future<void> stop() async {
    if (!isSupported) return;
    // Maria's screens and S0 stay behind the phone's lock.
    FlutterForegroundTask.setOnLockScreenVisibility(false);
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.stopService();
    }
    await clearAllState();
  }

  @override
  Future<bool> isRunning() async {
    if (!isSupported) return false;
    return FlutterForegroundTask.isRunningService;
  }

  @override
  Future<BackgroundLocationAccess> checkLocationAccess() async {
    if (!isSupported) return BackgroundLocationAccess.denied;
    final perm = await Geolocator.checkPermission();
    return switch (perm) {
      LocationPermission.always => BackgroundLocationAccess.always,
      LocationPermission.whileInUse => BackgroundLocationAccess.whileInUse,
      _ => BackgroundLocationAccess.denied,
    };
  }

  @override
  Future<BackgroundLocationAccess> requestAlwaysLocation() async {
    if (!isSupported) return BackgroundLocationAccess.denied;
    try {
      await _permissionsChannel.invokeMethod<bool>('requestBackgroundLocation');
    } on MissingPluginException {
      // Fallback if channel is absent.
    } on PlatformException {
      // Refused or unavailable.
    }
    return checkLocationAccess();
  }

  @override
  Future<Set<String>> readAskedPermissions() async {
    if (!isSupported) return {};
    final saved = await FlutterForegroundTask.getData<String>(
      key: _BackgroundFallKeys.askedPermissions,
    );
    return {...?saved?.split(',')};
  }

  @override
  Future<void> saveAskedPermissions(Set<String> names) async {
    if (!isSupported) return;
    await FlutterForegroundTask.saveData(
      key: _BackgroundFallKeys.askedPermissions,
      value: names.join(','),
    );
  }

  @override
  Future<void> sendCommand(Map<String, Object?> command) async {
    if (!isSupported) return;
    FlutterForegroundTask.sendDataToTask(command);
  }

  @override
  Future<void> saveFallAction(String action) async {
    if (!isSupported) return;
    await FlutterForegroundTask.saveData(
      key: _BackgroundFallKeys.fallAction,
      value: action,
    );
  }

  @override
  Future<void> setUiResumed(bool resumed) async {
    if (!isSupported) return;
    await FlutterForegroundTask.saveData(
      key: _BackgroundFallKeys.uiResumed,
      value: resumed,
    );
    FlutterForegroundTask.sendDataToTask({
      'type': 'ui_lifecycle',
      'resumed': resumed,
    });
  }

  @override
  Future<void> clearActiveFall() async {
    if (!isSupported) return;
    await FlutterForegroundTask.removeData(
      key: _BackgroundFallKeys.activeFallId,
    );
    await FlutterForegroundTask.removeData(
      key: _BackgroundFallKeys.activeFallDeadlineMs,
    );
  }

  @override
  Future<void> clearAllState() async {
    if (!isSupported) return;
    for (final key in _BackgroundFallKeys.all) {
      await FlutterForegroundTask.removeData(key: key);
    }
    await GranPalNotifications.cancelFallCheckAlert();
  }

  @override
  Future<PendingBackgroundFallCheck?> readActiveFallCheck() async {
    if (!isSupported) return null;
    final fallId = await FlutterForegroundTask.getData<String>(
      key: _BackgroundFallKeys.activeFallId,
    );
    final deadlineMs = await FlutterForegroundTask.getData<int>(
      key: _BackgroundFallKeys.activeFallDeadlineMs,
    );
    if (fallId == null || fallId.isEmpty || deadlineMs == null) return null;
    return PendingBackgroundFallCheck(
      fallId: fallId,
      deadlineEpochMs: deadlineMs,
    );
  }

  @override
  Future<String?> readNotifiedEmergencyAlertId() async {
    if (!isSupported) return null;
    final id = await FlutterForegroundTask.getData<String>(
      key: _BackgroundFallKeys.notifiedEmergencyAlertId,
    );
    return (id == null || id.isEmpty) ? null : id;
  }

  @override
  Future<String?> takePendingSosAlertId() async {
    if (!isSupported) return null;
    final alertId = await FlutterForegroundTask.getData<String>(
      key: _BackgroundFallKeys.pendingSosAlertId,
    );
    if (alertId != null && alertId.isNotEmpty) {
      await FlutterForegroundTask.removeData(
        key: _BackgroundFallKeys.pendingSosAlertId,
      );
      return alertId;
    }
    return null;
  }

  @override
  Future<bool> claimFallResolution(String fallId) async {
    if (!isSupported) return true;
    final existing = await FlutterForegroundTask.getData<String>(
      key: _BackgroundFallKeys.resolvedFallId,
    );
    if (existing == fallId) return false;
    await FlutterForegroundTask.saveData(
      key: _BackgroundFallKeys.resolvedFallId,
      value: fallId,
    );
    return true;
  }
}

/// Thin wrapper managing GranPal's Android background fall-detection service.
///
/// Active in Grandpa's role and stopped in Maria's role; safe no-op on the web
/// preview and in tests with `UnavailableBackgroundFallEngine`.
abstract final class BackgroundFallService {
  /// The engine in use. Tests replace it with a fake.
  @visibleForTesting
  static BackgroundFallEngine engine = ForegroundTaskBackgroundFallEngine();

  static bool get isSupported => engine.isSupported;

  /// Must be called early (e.g. in `main()`) before the app mounts so IPC
  /// messages from an already-running service are never lost.
  static void initCommunicationPort() {
    if (!isSupported) return;
    try {
      FlutterForegroundTask.initCommunicationPort();
    } on Exception {
      // Safe no-op on unsupported platforms.
    }
  }

  /// Initializes the foreground service options and registers [onEvent].
  static void initialize({
    required void Function(BackgroundFallEvent event) onEvent,
  }) {
    try {
      engine.initialize(onEvent: onEvent);
    } on Exception {
      // Safe no-op when unsupported.
    }
  }

  /// Cleans up UI callback registrations when the root widget disposes.
  static void dispose() {
    try {
      engine.dispose();
    } on Exception {
      // Safe no-op.
    }
  }

  /// Starts or refreshes the `"GranPal is watching for falls"` service for Grandpa.
  static Future<bool> start() async {
    try {
      return await engine.start();
    } on Exception {
      return false;
    }
  }

  /// Stops the foreground service and clears stale background fall state.
  static Future<void> stop() async {
    try {
      await engine.stop();
    } on Exception {
      // Safe no-op when unsupported.
    }
  }

  /// Returns whether the background fall service is currently running.
  static Future<bool> isRunning() async {
    try {
      return await engine.isRunning();
    } on Exception {
      return false;
    }
  }

  static Future<BackgroundLocationAccess> checkLocationAccess() async {
    try {
      return await engine.checkLocationAccess();
    } on Exception {
      return BackgroundLocationAccess.denied;
    }
  }

  static Future<BackgroundLocationAccess> requestAlwaysLocation() async {
    try {
      return await engine.requestAlwaysLocation();
    } on Exception {
      return BackgroundLocationAccess.denied;
    }
  }

  /// Permissions GranPal has already asked for, so that a refusal is not
  /// questioned again on the next start.
  static Future<Set<String>> readAskedPermissions() async {
    try {
      return await engine.readAskedPermissions();
    } on Exception {
      return {};
    }
  }

  static Future<void> saveAskedPermissions(Set<String> names) async {
    try {
      await engine.saveAskedPermissions(names);
    } on Exception {
      // Best-effort: a question may then appear once more.
    }
  }

  /// Updates whether the main Flutter UI Activity is resumed (not screen-off /
  /// backgrounded) so falls while the screen is off never get dropped.
  static Future<void> setUiResumed(bool resumed) async {
    try {
      await engine.setUiResumed(resumed);
    } on Exception {
      // Best-effort.
    }
  }

  /// Tells the background service to stop its countdown/alerts because the UI
  /// has taken over or resolved [fallId]. Also clears active fall keys directly
  /// so concurrent resume checks cannot open a duplicate E2.
  static Future<void> handOffToUi(String fallId) async {
    try {
      await engine.clearActiveFall();
      await engine.saveFallAction('handoff:$fallId');
      await engine.sendCommand({'type': 'handoff_to_ui', 'fallId': fallId});
      await GranPalNotifications.cancelFallCheckAlert();
    } on Exception {
      // Best-effort handoff.
    }
  }

  /// Records **I’m OK** from the background notification banner action button
  /// without needing to launch GranPal's UI. Uses a dedicated non-shared SQLite
  /// connection and deterministic alert ID so it cannot corrupt main-isolate
  /// transactions or create duplicate records.
  static Future<void> handleBannerOkayAction(String fallId) async {
    SqfliteGranPalDatabase? db;
    GranPalRepository? repo;
    try {
      await engine.clearActiveFall();
      await engine.saveFallAction('ok:$fallId');
      await engine.sendCommand({'type': 'stop_fall_alerts', 'fallId': fallId});
      await GranPalNotifications.cancelFallCheckAlert();
      await GranPalVibration.cancel();
      if (!await claimFallResolution(fallId)) return;
      db = SqfliteGranPalDatabase(singleInstance: false);
      repo = GranPalRepository(db);
      await repo.initialize(checkMissedDoses: false);
      await repo.recordFallCheckOk(alertId: backgroundFallOkAlertId(fallId));
    } on Exception {
      // Best-effort background resolution.
    } finally {
      repo?.dispose();
      await db?.close();
    }
  }

  /// Tells the background service to stop its countdown/TTS/vibration when the
  /// UI resolves [fallId] (without letting the background isolate double-write).
  static Future<void> notifyFallResolved(
    String fallId, {
    required bool needHelp,
  }) async {
    try {
      final tag = needHelp ? 'help' : 'ok';
      await engine.clearActiveFall();
      await engine.saveFallAction('$tag:$fallId');
      await engine.sendCommand({'type': 'stop_fall_alerts', 'fallId': fallId});
      await GranPalNotifications.cancelFallCheckAlert();
    } on Exception {
      // Best-effort.
    }
  }

  /// Resets the background detector after E2 closes so movement while tapping
  /// does not immediately re-trigger a safety check.
  static Future<void> resetDetector() async {
    try {
      await engine.sendCommand({'type': 'reset_detector'});
    } on Exception {
      // Safe no-op.
    }
  }

  /// Refreshes the background location stream after location permissions change.
  static Future<void> refreshBackgroundLocation() async {
    try {
      await engine.sendCommand({'type': 'refresh_background_location'});
    } on Exception {
      // Safe no-op.
    }
  }

  static Future<void> clearAllState() async {
    try {
      await engine.clearAllState();
    } on Exception {
      // Safe no-op.
    }
  }

  static Future<PendingBackgroundFallCheck?> readActiveFallCheck() async {
    try {
      return await engine.readActiveFallCheck();
    } on Exception {
      return null;
    }
  }

  static Future<String?> readNotifiedEmergencyAlertId() async {
    try {
      return await engine.readNotifiedEmergencyAlertId();
    } on Exception {
      return null;
    }
  }

  static Future<String?> takePendingSosAlertId() async {
    try {
      return await engine.takePendingSosAlertId();
    } on Exception {
      return null;
    }
  }

  static Future<bool> claimFallResolution(String fallId) async {
    try {
      return await engine.claimFallResolution(fallId);
    } on Exception {
      return true;
    }
  }
}
