import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    show
        AndroidNotificationAction,
        DidReceiveBackgroundNotificationResponseCallback;
import 'package:granpal/services/background_fall_service.dart';
import 'package:granpal/services/elder_location_service.dart';
import 'package:granpal/services/fall_detector.dart';
import 'package:granpal/services/granpal_notifications.dart';
import 'package:granpal/services/speech_recognition.dart';
import 'package:granpal/services/text_to_speech.dart';
import 'package:granpal/services/vibration.dart';

/// Stand-ins for the Android packages (speech, vibration, GPS, motion
/// sensor, notifications, background fall service) that behave like the web
/// preview: nothing is available.
///
/// `flutter test` runs without Android, so the real packages would fail.
/// `test/flutter_test_config.dart` installs these before every test file;
/// tests that need a feature install their own fake and restore these after.
void useAndroidStandIns() {
  TextToSpeech.engine = UnavailableSpeechEngine();
  SpeechRecognition.engine = UnavailableSpeechRecognitionEngine();
  SpeechRecognition.resetForTest();
  GranPalVibration.engine = UnavailableVibrationEngine();
  ElderLocationService.engine = UnavailableLocationEngine();
  FallDetectionService.engine = UnavailableAccelerometerEngine();
  GranPalNotifications.engine = UnavailableNotificationEngine();
  GranPalNotifications.resetForTest();
  BackgroundFallService.engine = UnavailableBackgroundFallEngine();
}

class UnavailableSpeechEngine implements SpeechEngine {
  @override
  void Function(String id)? onDone;

  @override
  Future<bool> speak(String id, String text) async => false;

  @override
  Future<void> stop() async {}
}

class UnavailableSpeechRecognitionEngine implements SpeechRecognitionEngine {
  // Nothing to ask for, so no microphone question appears in other tests.
  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<bool> startListening({
    required SpeechTranscriptCallback onResult,
    void Function()? onNoMatch,
    void Function(String error)? onError,
    void Function()? onDone,
    Duration listenFor = const Duration(seconds: 12),
    Duration pauseFor = const Duration(seconds: 3),
    bool allowPartialFallback = true,
  }) async => false;

  @override
  Future<void> stop() async {}

  @override
  Future<void> cancel() async {}
}

class UnavailableVibrationEngine implements VibrationEngine {
  @override
  Future<bool> vibrate(VibrationPattern pattern) async => false;

  @override
  Future<void> cancel() async {}
}

class UnavailableLocationEngine implements LocationEngine {
  @override
  Future<bool> start({
    required bool requestPermission,
    required LocationFixCallback onFix,
  }) async => false;

  @override
  Future<void> stop() async {}
}

class UnavailableAccelerometerEngine implements AccelerometerEngine {
  @override
  Future<bool> start(
    void Function(AccelerometerSample sample) onSample,
  ) async => false;

  @override
  Future<void> stop() async {}
}

class UnavailableNotificationEngine implements NotificationEngine {
  @override
  Future<({String payload, String? actionId})?> initialize({
    required NotificationTapCallback onTap,
    DidReceiveBackgroundNotificationResponseCallback? onBackgroundResponse,
  }) async => null;

  @override
  Future<bool> areNotificationsEnabled() async => true;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<bool> canUseFullScreenIntent() async => true;

  @override
  Future<bool> requestFullScreenIntentPermission() async => false;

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
  }) async {}

  @override
  Future<void> schedule({
    required int id,
    required NotificationChannelKind channel,
    required DateTime scheduledAt,
    required String title,
    required String body,
    required String payload,
  }) async {}

  @override
  Future<void> cancel(int id) async {}

  @override
  Future<void> cancelAll() async {}
}

class UnavailableBackgroundFallEngine implements BackgroundFallEngine {
  @override
  bool get isSupported => false;

  @override
  void initialize({
    required void Function(BackgroundFallEvent event) onEvent,
  }) {}

  @override
  void dispose() {}

  @override
  Future<bool> start() async => false;

  @override
  Future<void> stop() async {}

  @override
  Future<bool> isRunning() async => false;

  @override
  Future<BackgroundLocationAccess> checkLocationAccess() async =>
      BackgroundLocationAccess.denied;

  @override
  Future<BackgroundLocationAccess> requestAlwaysLocation() async =>
      BackgroundLocationAccess.denied;

  @override
  Future<Set<String>> readAskedPermissions() async => {};

  @override
  Future<void> saveAskedPermissions(Set<String> names) async {}

  @override
  Future<void> sendCommand(Map<String, Object?> command) async {}

  @override
  Future<void> saveFallAction(String action) async {}

  @override
  Future<void> setUiResumed(bool resumed) async {}

  @override
  Future<void> clearActiveFall() async {}

  @override
  Future<void> clearAllState() async {}

  @override
  Future<PendingBackgroundFallCheck?> readActiveFallCheck() async => null;

  @override
  Future<String?> readNotifiedEmergencyAlertId() async => null;

  @override
  Future<String?> takePendingSosAlertId() async => null;

  @override
  Future<bool> claimFallResolution(String fallId) async => true;
}
