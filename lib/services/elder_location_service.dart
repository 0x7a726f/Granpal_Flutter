import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

/// A GPS location reading with a short place label.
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

/// Receives one GPS reading. [label] may be empty when no address is known.
typedef LocationFixCallback = void Function(
  double latitude,
  double longitude,
  String label,
);

/// The GPS engine behind [ElderLocationService]. Tests replace it with a fake.
abstract class LocationEngine {
  /// Starts GPS updates. When [requestPermission] is `true`, Android asks for
  /// location permission if it is not granted yet. Returns `true` when
  /// updates are active.
  Future<bool> start({
    required bool requestPermission,
    required LocationFixCallback onFix,
  });

  /// Stops GPS updates.
  Future<void> stop();
}

/// Android GPS through the `geolocator` package, with place names from
/// Android's geocoder through the `geocoding` package.
///
/// It uses Android's own `LocationManager` (`forceLocationManager`), not
/// Google Play's location service: Google's service shows its own "Location
/// Accuracy" consent dialog over the app (seen on the API 37 emulator on
/// 16 Dec), and the app also works on phones and emulator images without
/// Google Play.
///
/// The web preview does not ask for location (returns `false`), as decided
/// in `plan.md`.
class PackageLocationEngine implements LocationEngine {
  /// How often Android sends a new reading, and the smallest move reported.
  static const updateInterval = Duration(seconds: 5);
  static const minimumDistanceMetres = 10;

  static Geocoding? _geocoding;

  StreamSubscription<Position>? _subscription;
  int _session = 0;
  int _fixSerial = 0;
  double? _lastLatitude;
  double? _lastLongitude;

  @override
  Future<bool> start({
    required bool requestPermission,
    required LocationFixCallback onFix,
  }) async {
    if (kIsWeb) return false;
    _cancelSubscription();
    final session = ++_session;

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied && requestPermission) {
      permission = await Geolocator.requestPermission();
    }
    if (session != _session) return false;
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      return false;
    }

    void deliver(Position position) =>
        _deliver(session, position.latitude, position.longitude, onFix);

    final last = await Geolocator.getLastKnownPosition(
      forceAndroidLocationManager: true,
    );
    if (session != _session) return false;
    if (last != null) deliver(last);

    _subscription =
        Geolocator.getPositionStream(
          locationSettings: AndroidSettings(
            forceLocationManager: true,
            distanceFilter: minimumDistanceMetres,
            intervalDuration: updateInterval,
          ),
        ).listen(
          deliver,
          // Location turned off in Android settings: the app restarts
          // updates when it is opened again.
          onError: (Object _) {},
        );
    return true;
  }

  Future<void> _deliver(
    int session,
    double latitude,
    double longitude,
    LocationFixCallback onFix,
  ) async {
    if (latitude == _lastLatitude && longitude == _lastLongitude) return;
    _lastLatitude = latitude;
    _lastLongitude = longitude;
    final serial = ++_fixSerial;
    final label = await placeLabel(latitude, longitude);
    // Drop the reading if GPS stopped or a newer reading arrived meanwhile.
    if (session != _session || serial != _fixSerial) return;
    onFix(latitude, longitude, label);
  }

  /// Street name of a place, for the app and for the fall service. Empty when
  /// there is no geocoder, or no answer within 2 seconds (without internet
  /// Android never answers): the coordinates are shown instead, and an SOS
  /// does not wait.
  static Future<String> placeLabel(double latitude, double longitude) async {
    try {
      final geocoding = _geocoding ??= Geocoding(locale: const Locale('en'));
      final places = await geocoding
          .placemarkFromCoordinates(latitude, longitude)
          .timeout(const Duration(seconds: 2));
      return formatPlacemark(places.firstOrNull) ?? '';
    } catch (_) {
      return '';
    }
  }

  /// A short "Street, City" label, like the seeded "Near Syntagma, Athens".
  static String? formatPlacemark(Placemark? place) {
    if (place == null) return null;
    String? firstFilled(List<String?> values) {
      for (final value in values) {
        final trimmed = value?.trim() ?? '';
        if (trimmed.isNotEmpty) return trimmed;
      }
      return null;
    }

    final name = place.name?.trim() ?? '';
    final nameIsNumber = RegExp(r'^[\d-]+$').hasMatch(name);
    final primary = firstFilled([
      place.thoroughfare,
      place.subLocality,
      if (!nameIsNumber) name,
    ]);
    final secondary = firstFilled([
      place.locality,
      place.administrativeArea,
      place.country,
    ]);
    final parts = <String>{?primary, ?secondary};
    if (parts.isNotEmpty) return parts.join(', ');
    return firstFilled([place.street]);
  }

  void _cancelSubscription() {
    unawaited(_subscription?.cancel());
    _subscription = null;
    _lastLatitude = null;
    _lastLongitude = null;
  }

  @override
  Future<void> stop() async {
    _session++;
    _cancelSubscription();
  }
}

/// Streams GPS updates from Android behind a thin wrapper.
///
/// When GPS is unavailable (the web preview, tests without a fake engine),
/// [start] returns `false` and [stop] does nothing.
abstract final class ElderLocationService {
  /// The engine in use. Tests replace it with a fake.
  @visibleForTesting
  static LocationEngine engine = PackageLocationEngine();

  static int _startId = 0;
  static void Function(ElderLocationFix fix)? _onLocation;

  static void _handleFix(int startId, double lat, double lon, String label) {
    if (startId != _startId) return;
    final callback = _onLocation;
    if (callback == null) return;
    if (!lat.isFinite ||
        !lon.isFinite ||
        lat < -90 ||
        lat > 90 ||
        lon < -180 ||
        lon > 180) {
      return;
    }

    final trimmed = label.trim();
    callback(
      ElderLocationFix(
        latitude: lat,
        longitude: lon,
        label: trimmed.isEmpty ? formatCoordinatesLabel(lat, lon) : trimmed,
      ),
    );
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
    final id = ++_startId;
    _onLocation = onLocation;
    try {
      final started = await engine.start(
        requestPermission: requestPermission,
        onFix: (lat, lon, label) => _handleFix(id, lat, lon, label),
      );
      if (!started && _startId == id) {
        _onLocation = null;
      }
      return started;
    } on Exception {
      // MissingPluginException or PlatformException: no GPS.
      if (_startId == id) _onLocation = null;
      return false;
    }
  }

  /// Stops receiving GPS updates.
  static Future<void> stop() async {
    _startId++;
    _onLocation = null;
    try {
      await engine.stop();
    } on Exception {
      // Safe no-op when GPS is unavailable or cannot stop.
    }
  }

  @visibleForTesting
  static void resetForTest() {
    _startId = 0;
    _onLocation = null;
  }
}
