import 'package:flutter/services.dart';

import '../data/models/location_snapshot.dart';

abstract final class MapsDirections {
  static const _channel = MethodChannel('granpal/maps');

  static Uri urlFor(LocationSnapshot location) => Uri.https(
    'www.google.com',
    '/maps/dir/',
    {'api': '1', 'destination': '${location.latitude},${location.longitude}'},
  );

  static Future<bool> open(LocationSnapshot location) async {
    try {
      return await _channel.invokeMethod<bool>(
            'directions',
            urlFor(location).toString(),
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
