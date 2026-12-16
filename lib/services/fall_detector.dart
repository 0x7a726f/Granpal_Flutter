import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';

/// A single 3-axis accelerometer reading in m/s² (including gravity).
class AccelerometerSample {
  const AccelerometerSample({
    required this.x,
    required this.y,
    required this.z,
    required this.timestampMs,
  });

  final double x;
  final double y;
  final double z;
  final int timestampMs;

  /// Euclidean acceleration magnitude in m/s².
  double get magnitude => math.sqrt(x * x + y * y + z * z);
}

/// Pure-Dart fall detector looking for a sharp impact spike followed by
/// sustained stillness near 1 g.
///
/// Defaults are calibrated for both handheld drops and the Android Emulator's
/// **Extended controls → Virtual sensors** panel.
class FallDetector {
  FallDetector({
    this.impactThreshold = 22.0,
    this.gravity = 9.81,
    this.stillnessTolerance = 2.0,
    this.stillnessDurationMs = 1500,
    this.postImpactWindowMs = 4500,
    this.cooldownMs = 10000,
  });

  /// Minimum total acceleration magnitude (m/s²) treated as an impact spike.
  final double impactThreshold;

  /// Expected resting gravity magnitude (m/s²).
  final double gravity;

  /// Maximum deviation from [gravity] (m/s²) counted as stillness.
  final double stillnessTolerance;

  /// Continuous stillness duration (ms) required after impact to confirm a fall.
  final int stillnessDurationMs;

  /// Maximum time (ms) after the latest impact spike within which stillness
  /// must begin before returning to idle.
  final int postImpactWindowMs;

  /// Quiet period (ms) after a confirmed fall during which samples are ignored.
  final int cooldownMs;

  int? _impactTimestampMs;
  int? _stillnessStartMs;
  int? _cooldownUntilMs;
  int? _lastTimestampMs;

  /// Feeds [sample] into the detector and returns `true` once when a sharp
  /// impact is followed by sustained stillness.
  bool addSample(AccelerometerSample sample) {
    if (!sample.x.isFinite || !sample.y.isFinite || !sample.z.isFinite) {
      return false;
    }
    final ts = sample.timestampMs;
    if (_lastTimestampMs != null && ts < _lastTimestampMs!) {
      return false;
    }
    _lastTimestampMs = ts;

    final cooldownUntil = _cooldownUntilMs;
    if (cooldownUntil != null) {
      if (ts < cooldownUntil) return false;
      _cooldownUntilMs = null;
    }

    final magnitude = sample.magnitude;
    if (!magnitude.isFinite) return false;

    final impactTs = _impactTimestampMs;
    if (impactTs != null &&
        _stillnessStartMs == null &&
        ts - impactTs > postImpactWindowMs) {
      _impactTimestampMs = null;
    }

    if (magnitude >= impactThreshold) {
      _impactTimestampMs = ts;
      _stillnessStartMs = null;
      return false;
    }

    final activeImpactTs = _impactTimestampMs;
    if (activeImpactTs == null) {
      return false;
    }

    if ((magnitude - gravity).abs() <= stillnessTolerance) {
      final stillStart = _stillnessStartMs ??= ts;
      if (ts - stillStart >= stillnessDurationMs) {
        _impactTimestampMs = null;
        _stillnessStartMs = null;
        _cooldownUntilMs = ts + cooldownMs;
        return true;
      }
    } else {
      _stillnessStartMs = null;
      if (ts - activeImpactTs > postImpactWindowMs) {
        _impactTimestampMs = null;
      }
    }

    return false;
  }

  /// Clears any in-progress impact, stillness, and cooldown tracking.
  void reset() {
    _impactTimestampMs = null;
    _stillnessStartMs = null;
    _cooldownUntilMs = null;
    _lastTimestampMs = null;
  }
}

/// The motion-sensor engine behind [FallDetectionService]. Tests replace it
/// with a fake.
abstract class AccelerometerEngine {
  /// Starts sending accelerometer samples to [onSample]. Returns `true` when
  /// the sensor is being read.
  Future<bool> start(void Function(AccelerometerSample sample) onSample);

  /// Stops reading the sensor.
  Future<void> stop();
}

/// Android's accelerometer, through the `sensors_plus` package.
///
/// Readings come every ~20 ms ("game" rate). To keep work low, calm readings
/// are passed on at most every [throttle]; any reading of at least
/// [spikeThreshold] m/s² is always passed on so no impact is missed. The web
/// preview does not read the sensor (returns `false`), as decided in
/// `plan.md`.
class PackageAccelerometerEngine implements AccelerometerEngine {
  static const throttle = Duration(milliseconds: 45);
  static const spikeThreshold = 18.0;

  final Stopwatch _clock = Stopwatch()..start();
  StreamSubscription<AccelerometerEvent>? _subscription;
  int? _lastSentMs;

  @override
  Future<bool> start(void Function(AccelerometerSample sample) onSample) async {
    if (kIsWeb) return false;
    // No awaits before listening, so a stop() that follows cannot be missed.
    unawaited(_subscription?.cancel());
    _lastSentMs = null;
    _subscription =
        accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval)
            .listen(
              (event) {
                final sample = AccelerometerSample(
                  x: event.x,
                  y: event.y,
                  z: event.z,
                  timestampMs: _clock.elapsedMilliseconds,
                );
                final lastSent = _lastSentMs;
                final isSpike = sample.magnitude >= spikeThreshold;
                if (!isSpike &&
                    lastSent != null &&
                    sample.timestampMs - lastSent < throttle.inMilliseconds) {
                  return;
                }
                _lastSentMs = sample.timestampMs;
                onSample(sample);
              },
              // A phone without an accelerometer: fall detection stays off.
              onError: (Object _) {},
            );
    return true;
  }

  @override
  Future<void> stop() async {
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
  }
}

/// Reads Android's accelerometer behind a thin wrapper and feeds the samples
/// to [FallDetector].
///
/// When the sensor is unavailable (the web preview, tests without a fake
/// engine), [start] returns `false` and [stop] does nothing.
abstract final class FallDetectionService {
  /// The engine in use. Tests replace it with a fake.
  @visibleForTesting
  static AccelerometerEngine engine = PackageAccelerometerEngine();

  static int _startId = 0;
  static VoidCallback? _onFallDetected;
  static FallDetector? _detector;

  static void _handleSample(int startId, AccelerometerSample sample) {
    if (startId != _startId) return;
    final callback = _onFallDetected;
    final detector = _detector;
    if (callback == null || detector == null) return;
    if (!sample.x.isFinite || !sample.y.isFinite || !sample.z.isFinite) {
      return;
    }
    if (detector.addSample(sample)) {
      callback();
    }
  }

  /// Starts accelerometer monitoring and calls [onFallDetected] when a fall
  /// pattern is detected.
  ///
  /// Returns `true` if Android started reading the accelerometer.
  static Future<bool> start({
    required VoidCallback onFallDetected,
    FallDetector? detector,
  }) async {
    final id = ++_startId;
    _onFallDetected = onFallDetected;
    _detector = detector ?? FallDetector();
    try {
      final started = await engine.start((sample) => _handleSample(id, sample));
      if (_startId != id) return false;
      if (!started) {
        _onFallDetected = null;
        _detector = null;
      }
      return started;
    } on Exception {
      // MissingPluginException or PlatformException: no sensor.
      if (_startId == id) {
        _onFallDetected = null;
        _detector = null;
      }
      return false;
    }
  }

  /// Stops accelerometer monitoring.
  static Future<void> stop() async {
    _startId++;
    _onFallDetected = null;
    _detector = null;
    try {
      await engine.stop();
    } on Exception {
      // Safe no-op when the sensor is unavailable or cannot stop.
    }
  }

  /// Resets the active detector so movement while E2 was open cannot trigger
  /// another safety check right after closing.
  static void resetDetector() {
    _detector?.reset();
  }

  @visibleForTesting
  static void resetForTest() {
    _startId = 0;
    _onFallDetected = null;
    _detector = null;
  }
}
