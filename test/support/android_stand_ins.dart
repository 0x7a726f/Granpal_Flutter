import 'package:granpal/services/elder_location_service.dart';
import 'package:granpal/services/fall_detector.dart';
import 'package:granpal/services/granpal_notifications.dart';
import 'package:granpal/services/text_to_speech.dart';
import 'package:granpal/services/vibration.dart';

/// Stand-ins for the Android packages (speech, vibration, GPS, motion
/// sensor, notifications) that behave like the web preview: nothing is
/// available.
///
/// `flutter test` runs without Android, so the real packages would fail.
/// `test/flutter_test_config.dart` installs these before every test file;
/// tests that need a feature install their own fake and restore these after.
void useAndroidStandIns() {
  TextToSpeech.engine = UnavailableSpeechEngine();
  GranPalVibration.engine = UnavailableVibrationEngine();
  ElderLocationService.engine = UnavailableLocationEngine();
  FallDetectionService.engine = UnavailableAccelerometerEngine();
  GranPalNotifications.engine = UnavailableNotificationEngine();
  GranPalNotifications.resetForTest();
}

class UnavailableSpeechEngine implements SpeechEngine {
  @override
  void Function(String id)? onDone;

  @override
  Future<bool> speak(String id, String text) async => false;

  @override
  Future<void> stop() async {}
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
  Future<String?> initialize({
    required void Function(String payload) onTap,
  }) async => null;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> show({
    required int id,
    required NotificationChannelKind channel,
    required String title,
    required String body,
    required String payload,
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
