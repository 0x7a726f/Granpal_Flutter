import 'package:flutter/services.dart';

/// Opens OpenStreetMap's copyright and licence page in the phone's browser,
/// as OpenStreetMap's attribution guidelines ask (the map credit links to
/// it). Returns false where no browser can open it, such as the web preview
/// and tests.
abstract final class MapLicence {
  static const _channel = MethodChannel('granpal/links');

  static final Uri url = Uri.https('www.openstreetmap.org', '/copyright');

  /// The address as people read it, for when the page cannot be opened.
  static const String readableAddress = 'openstreetmap.org/copyright';

  static Future<bool> open() async {
    try {
      return await _channel.invokeMethod<bool>('open', url.toString()) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
