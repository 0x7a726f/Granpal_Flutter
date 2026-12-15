import 'package:granpal/services/elder_location_service.dart';
import 'package:granpal/services/fall_detector.dart';
import 'package:granpal/services/text_to_speech.dart';
import 'package:granpal/services/vibration.dart';

/// Stand-ins for the Android packages (speech, vibration, GPS, motion
/// sensor) that behave like the web preview: nothing is available.
///
/// `flutter test` runs without Android, so the real packages would fail.
/// `test/flutter_test_config.dart` installs these before every test file;
/// tests that need a feature install their own fake and restore these after.
void useAndroidStandIns() {
  TextToSpeech.engine = UnavailableSpeechEngine();
  GranPalVibration.engine = UnavailableVibrationEngine();
  ElderLocationService.engine = UnavailableLocationEngine();
  FallDetectionService.engine = UnavailableAccelerometerEngine();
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
