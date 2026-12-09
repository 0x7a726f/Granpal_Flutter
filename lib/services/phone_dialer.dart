import 'package:flutter/services.dart';

/// Opens the platform dialer when one is available.
abstract final class PhoneDialer {
  static const _channel = MethodChannel('granpal/phone');

  static Future<bool> open(String number) async {
    try {
      return await _channel.invokeMethod<bool>('dial', number) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
