import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// A GPS location reading delivered from Android's `LocationManager`.
class ElderLocationFix {
  const ElderLocationFix({
    required this.latitude,
    required this.longitude,
    required this.label,
  });

  final double latitude;
  final double longitude;
  final String label;
}

/// Streams GPS updates from Android behind a thin platform-channel wrapper.
///
/// On platforms without the `granpal/location` channel (such as the web preview
/// and tests without a mock handler), [start] returns `false` and [stop] does
/// nothing.
abstract final class ElderLocationService {
  static const channel = MethodChannel('granpal/location');

  static bool _handlerRegistered = false;
  static int _startId = 0;
  static void Function(ElderLocationFix fix)? _onLocation;

  static void _ensureHandlerRegistered() {
    if (_handlerRegistered) return;
    _handlerRegistered = true;
    channel.setMethodCallHandler(_handleNativeCall);
  }

  static Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method != 'onLocation') return;
    final callback = _onLocation;
    if (callback == null) return;
    final raw = call.arguments;
    if (raw is! Map) return;

    final lat = (raw['latitude'] as num?)?.toDouble();
    final lon = (raw['longitude'] as num?)?.toDouble();
    if (lat == null ||
        lon == null ||
        !lat.isFinite ||
        !lon.isFinite ||
        lat < -90 ||
        lat > 90 ||
        lon < -180 ||
        lon > 180) {
      return;
    }

    final rawLabel = (raw['label'] as String?)?.trim() ?? '';
    final label = rawLabel.isEmpty
        ? formatCoordinatesLabel(lat, lon)
        : rawLabel;

    callback(ElderLocationFix(latitude: lat, longitude: lon, label: label));
  }

  /// Formats a concise coordinate fallback label when offline or un-geocoded.
  static String formatCoordinatesLabel(double latitude, double longitude) =>
      '${latitude.toStringAsFixed(4)}, ${longitude.toStringAsFixed(4)}';

  /// Starts receiving GPS updates.
  ///
  /// When [requestPermission] is `true`, Android asks once for location
  /// permission if not yet granted. Returns `true` when updates are active.
  static Future<bool> start({
    required void Function(ElderLocationFix fix) onLocation,
    bool requestPermission = true,
  }) async {
    _ensureHandlerRegistered();
    final id = ++_startId;
    _onLocation = onLocation;
    try {
      final started =
          await channel.invokeMethod<bool>('start', <String, Object>{
            'requestPermission': requestPermission,
          }) ??
          false;
      if (!started && _startId == id) {
        _onLocation = null;
      }
      return started;
    } on MissingPluginException {
      if (_startId == id) _onLocation = null;
      return false;
    } on PlatformException {
      if (_startId == id) _onLocation = null;
      return false;
    }
  }

  /// Stops receiving GPS updates.
  static Future<void> stop() async {
    _startId++;
    _onLocation = null;
    try {
      await channel.invokeMethod<void>('stop');
    } on MissingPluginException {
      // Safe no-op on the web preview and tests.
    } on PlatformException {
      // Safe no-op if the platform cannot stop location updates.
    }
  }

  @visibleForTesting
  static void resetForTest() {
    _startId = 0;
    _onLocation = null;
    _handlerRegistered = false;
    channel.setMethodCallHandler(null);
  }
}
