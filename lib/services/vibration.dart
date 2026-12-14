import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Distinct haptic/vibration patterns used across Grandpa's elder screens.
enum VibrationPattern {
  /// Three brisk pulses when E2 fall safety check opens.
  fallCheck('fallCheck'),

  /// Stronger, longer pulses when E2's countdown turns red (last 5 seconds).
  fallCheckUrgent('fallCheckUrgent'),

  /// Two gentle pulses when E4 medication reminder opens.
  medicationReminder('medicationReminder'),

  /// Rising tactile pulses while Grandpa holds E1's 2-second SOS button.
  sosHold('sosHold');

  const VibrationPattern(this.wireName);

  /// Identifier sent over the `granpal/vibration` platform channel.
  final String wireName;
}

/// Triggers Android vibration patterns behind a thin wrapper.
///
/// On platforms without the `granpal/vibration` channel (such as the web
/// preview and tests without a mock handler), [vibrate] returns `false` and
/// [cancel] does nothing.
abstract final class GranPalVibration {
  static const channel = MethodChannel('granpal/vibration');

  static Object? _activeOwner;

  /// Plays [pattern] on Android. Returns `true` if the vibrator accepted it.
  static Future<bool> vibrate(VibrationPattern pattern, {Object? owner}) async {
    _activeOwner = owner;
    try {
      final started =
          await channel.invokeMethod<bool>('vibrate', pattern.wireName) ??
          false;
      if (!started && identical(_activeOwner, owner)) {
        _activeOwner = null;
      }
      return started;
    } on MissingPluginException {
      if (identical(_activeOwner, owner)) _activeOwner = null;
      return false;
    } on PlatformException {
      if (identical(_activeOwner, owner)) _activeOwner = null;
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
    _activeOwner = null;
    try {
      await channel.invokeMethod<void>('cancel');
    } on MissingPluginException {
      // Safe no-op on the web preview and tests.
    } on PlatformException {
      // Safe no-op if the platform vibrator cannot cancel.
    }
  }

  @visibleForTesting
  static void resetForTest() {
    _activeOwner = null;
  }
}
