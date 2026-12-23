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

/// Pure-Dart fall detector looking for three things in a row: falling, a hard
/// hit, and then stillness near 1 g.
///
/// While something falls, the accelerometer reads close to zero instead of
/// 1 g. Putting the phone on a desk or tapping it also gives a hit and then
/// stillness, but no falling first, so it does not count.
class FallDetector {
  FallDetector({
    this.fallingThreshold = defaultFallingThreshold,
    this.fallingDurationMs = 100,
    this.fallToImpactMs = 500,
    this.impactThreshold = 22.0,
    this.gravity = 9.81,
    this.stillnessTolerance = 2.0,
    this.stillnessDurationMs = 1500,
    this.postImpactWindowMs = 4500,
    this.cooldownMs = 10000,
  });

  /// Below this total acceleration (m/s², about 0.6 g) the phone is falling.
  static const double defaultFallingThreshold = 6.0;
  final double fallingThreshold;

  /// How long (ms) the phone must be falling. 100 ms is a drop of about 5 cm,
  /// so a phone put down on a desk does not count.
  final int fallingDurationMs;

  /// Maximum time (ms) between falling and the impact spike.
  final int fallToImpactMs;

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

  int? _fallingSinceMs;
  int? _fellAtMs;
  int? _impactTimestampMs;
  int? _stillnessStartMs;
  int? _cooldownUntilMs;
  int? _lastTimestampMs;

  /// Feeds [sample] into the detector and returns `true` once when falling
  /// and a sharp impact are followed by sustained stillness.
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

    if (magnitude <= fallingThreshold) {
      final since = _fallingSinceMs ??= ts;
      if (ts - since >= fallingDurationMs) _fellAtMs = ts;
    } else {
      _fallingSinceMs = null;
    }

    final impactTs = _impactTimestampMs;
    if (impactTs != null &&
        _stillnessStartMs == null &&
        ts - impactTs > postImpactWindowMs) {
      _impactTimestampMs = null;
    }

    if (magnitude >= impactThreshold) {
      // After the first hit of a fall, later ones (a bounce) count too.
      final fellAt = _fellAtMs;
      if (_impactTimestampMs != null ||
          (fellAt != null && ts - fellAt <= fallToImpactMs)) {
        _impactTimestampMs = ts;
      }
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
        _fallingSinceMs = null;
        _fellAtMs = null;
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

  /// Clears any in-progress fall, impact, stillness, and cooldown tracking.
  void reset() {
    _fallingSinceMs = null;
    _fellAtMs = null;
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
/// are passed on at most every [throttle]; the readings of a fall or a hit
/// ([isImportant]) are always passed on so none is missed. The web
/// preview does not read the sensor (returns `false`), as decided in
/// `plan.md`.
class PackageAccelerometerEngine implements AccelerometerEngine {
  static const throttle = Duration(milliseconds: 45);
  static const spikeThreshold = 18.0;

  /// Whether [sample] can be part of a fall: near-weightless, or a hit.
  static bool isImportant(AccelerometerSample sample) =>
      sample.magnitude >= spikeThreshold ||
      sample.magnitude <= FallDetector.defaultFallingThreshold;

  /// [event] with the sensor's own time, which stays right when the phone is
  /// busy and hands over several readings at once.
  static AccelerometerSample sampleFrom(AccelerometerEvent event) =>
      AccelerometerSample(
        x: event.x,
        y: event.y,
        z: event.z,
        timestampMs: event.timestamp.millisecondsSinceEpoch,
      );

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
                final sample = sampleFrom(event);
                final lastSent = _lastSentMs;
                if (!isImportant(sample) &&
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
