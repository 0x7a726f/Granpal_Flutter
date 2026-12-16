import 'package:flutter/foundation.dart';
import 'package:vibration/vibration.dart';

/// Distinct haptic/vibration patterns used across Grandpa's elder screens.
///
/// [timings] alternate pause and vibration lengths in milliseconds, starting
/// with a pause; [amplitudes] give the strength (0–255) of each step.
enum VibrationPattern {
  /// Three brisk pulses when E2 fall safety check opens.
  fallCheck(
    timings: [0, 260, 140, 260, 140, 260],
    amplitudes: [0, 200, 0, 200, 0, 200],
  ),

  /// Stronger, longer pulses when E2's countdown turns red (last 5 seconds).
  fallCheckUrgent(
    timings: [0, 650, 200, 650, 200, 650, 200, 650, 200, 650, 200, 550],
    amplitudes: [0, 255, 0, 255, 0, 255, 0, 255, 0, 255, 0, 255],
  ),

  /// Two gentle pulses when E4 medication reminder opens.
  medicationReminder(timings: [0, 160, 140, 160], amplitudes: [0, 140, 0, 140]),

  /// Rising tactile pulses while Grandpa holds E1's 2-second SOS button.
  sosHold(
    timings: [0, 80, 220, 120, 220, 160, 220, 220, 180, 320],
    amplitudes: [0, 120, 0, 155, 0, 190, 0, 225, 0, 255],
  );

  const VibrationPattern({required this.timings, required this.amplitudes});

  final List<int> timings;
  final List<int> amplitudes;
}

/// The vibration engine behind [GranPalVibration]. Tests replace it with a
/// fake.
abstract class VibrationEngine {
  /// Plays [pattern]. Returns `true` if the phone accepted it.
  Future<bool> vibrate(VibrationPattern pattern);

  /// Stops any vibration in progress.
  Future<void> cancel();
}

/// Android's vibrator, through the `vibration` package.
///
/// The web preview does not vibrate (returns `false`), as decided in
/// `plan.md`.
class PackageVibrationEngine implements VibrationEngine {
  @override
  Future<bool> vibrate(VibrationPattern pattern) async {
    if (kIsWeb) return false;
    // No Vibration.hasVibrator() check: the package answers `false` on every
    // emulator, while the emulator's virtual vibrator does record patterns.
    // Vibration.vibrate checks the real vibrator itself and does nothing on a
    // phone without one.
    await Vibration.vibrate(
      pattern: pattern.timings,
      intensities: pattern.amplitudes,
    );
    return true;
  }

  @override
  Future<void> cancel() async {
    if (kIsWeb) return;
    await Vibration.cancel();
  }
}

/// Triggers Android vibration patterns behind a thin wrapper.
///
/// When vibration is unavailable (the web preview, tests without a fake
/// engine), [vibrate] returns `false` and [cancel] does nothing.
abstract final class GranPalVibration {
  /// The engine in use. Tests replace it with a fake.
  @visibleForTesting
  static VibrationEngine engine = PackageVibrationEngine();

  static int _vibrateId = 0;
  static Object? _activeOwner;

  /// Plays [pattern] on Android. Returns `true` if the vibrator accepted it.
  static Future<bool> vibrate(VibrationPattern pattern, {Object? owner}) async {
    final id = ++_vibrateId;
    _activeOwner = owner;
    try {
      final started = await engine.vibrate(pattern);
      if (!started && _vibrateId == id) {
        _activeOwner = null;
      }
      return started;
    } on Exception {
      // MissingPluginException or PlatformException: no vibrator.
      if (_vibrateId == id) _activeOwner = null;
      return false;
    }
  }

  /// Cancels any ongoing vibration.
  ///
  /// When [owner] is supplied, cancellation runs only if [owner] started the
  /// active vibration—so an outgoing screen's `dispose` cannot stop a newer
  /// screen's pattern.
  static Future<void> cancel({Object? owner}) async {
    if (owner != null && !identical(_activeOwner, owner)) return;
    _vibrateId++;
    _activeOwner = null;
    try {
      await engine.cancel();
    } on Exception {
      // Safe no-op when the vibrator is unavailable or cannot cancel.
    }
  }

  @visibleForTesting
  static void resetForTest() {
    _vibrateId = 0;
    _activeOwner = null;
  }
}
