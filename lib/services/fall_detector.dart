import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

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

/// Streams Android accelerometer samples behind a thin platform-channel wrapper
/// and feeds them to [FallDetector].
///
/// On platforms without the `granpal/accelerometer` channel (such as the web
/// preview and tests without a mock handler), [start] returns `false` and
/// [stop] does nothing.
abstract final class FallDetectionService {
  static const channel = MethodChannel('granpal/accelerometer');

  static bool _handlerRegistered = false;
  static int _startId = 0;
  static VoidCallback? _onFallDetected;
  static FallDetector? _detector;

  static void _ensureHandlerRegistered() {
    if (_handlerRegistered) return;
    _handlerRegistered = true;
    channel.setMethodCallHandler(_handleNativeCall);
  }

  static double? _asDouble(Object? value) => switch (value) {
    num v => v.toDouble(),
    _ => null,
  };

  static Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method != 'onSample') return;
    final callback = _onFallDetected;
    final detector = _detector;
    if (callback == null || detector == null) return;
    final raw = call.arguments;
    if (raw is! Map) return;

    final x = _asDouble(raw['x']);
    final y = _asDouble(raw['y']);
    final z = _asDouble(raw['z']);
    final rawTimestamp = raw['timestampMs'];
    final int? timestampMs = switch (rawTimestamp) {
      int value => value,
      double value when value.isFinite => value.toInt(),
      _ => null,
    };
    if (x == null || y == null || z == null || timestampMs == null) return;
    if (!x.isFinite || !y.isFinite || !z.isFinite) return;

    final detected = detector.addSample(
      AccelerometerSample(x: x, y: y, z: z, timestampMs: timestampMs),
    );
    if (detected) {
      callback();
    }
  }

  /// Starts accelerometer monitoring and calls [onFallDetected] when a fall
  /// pattern is detected.
  ///
  /// Returns `true` if Android registered the accelerometer listener.
  static Future<bool> start({
    required VoidCallback onFallDetected,
    FallDetector? detector,
  }) async {
    _ensureHandlerRegistered();
    final id = ++_startId;
    _onFallDetected = onFallDetected;
    _detector = detector ?? FallDetector();
    try {
      final started = await channel.invokeMethod<bool>('start') ?? false;
      if (_startId != id) return false;
      if (!started) {
        _onFallDetected = null;
        _detector = null;
      }
      return started;
    } on MissingPluginException {
      if (_startId == id) {
        _onFallDetected = null;
        _detector = null;
      }
      return false;
    } on PlatformException {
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
      await channel.invokeMethod<void>('stop');
    } on MissingPluginException {
      // Safe no-op on the web preview and tests.
    } on PlatformException {
      // Safe no-op if the platform cannot stop accelerometer updates.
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
    _handlerRegistered = false;
    channel.setMethodCallHandler(null);
  }
}
