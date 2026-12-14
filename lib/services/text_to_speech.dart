import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Speaks prompts aloud through Android's built-in text-to-speech engine.
///
/// On platforms without the `granpal/tts` channel (such as the web preview
/// and widget tests without a mock handler), [speak] returns `false` and
/// [stop] does nothing.
abstract final class TextToSpeech {
  static const channel = MethodChannel('granpal/tts');

  static bool _handlerRegistered = false;
  static int _nextId = 0;
  static String? _activeUtteranceId;
  static Object? _activeOwner;
  static VoidCallback? _onComplete;

  static void _ensureHandlerRegistered() {
    if (_handlerRegistered) return;
    _handlerRegistered = true;
    channel.setMethodCallHandler(_handleNativeCall);
  }

  static Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method != 'onComplete') return;
    final utteranceId = call.arguments as String?;
    if (utteranceId == null || utteranceId != _activeUtteranceId) return;
    final callback = _onComplete;
    _clearActive();
    callback?.call();
  }

  /// Starts speaking [text] aloud, replacing any utterance in progress.
  ///
  /// Returns `true` if Android accepted the utterance and `false` on
  /// unsupported platforms or if the engine is unavailable. When speech ends,
  /// [onComplete] runs unless superseded by a newer utterance or [stop].
  static Future<bool> speak(
    String text, {
    Object? owner,
    VoidCallback? onComplete,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;
    _ensureHandlerRegistered();

    final utteranceId = 'tts_${++_nextId}';
    _activeUtteranceId = utteranceId;
    _activeOwner = owner;
    _onComplete = onComplete;

    try {
      final started =
          await channel.invokeMethod<bool>('speak', <String, String>{
            'id': utteranceId,
            'text': trimmed,
          }) ??
          false;
      if (!started && _activeUtteranceId == utteranceId) {
        _clearActive();
      }
      return started;
    } on MissingPluginException {
      if (_activeUtteranceId == utteranceId) _clearActive();
      return false;
    } on PlatformException {
      if (_activeUtteranceId == utteranceId) _clearActive();
      return false;
    }
  }

  /// Stops current speech.
  ///
  /// When [owner] is supplied, speech is stopped only if [owner] started the
  /// active utterance—so an outgoing screen's `dispose` cannot silence a new
  /// screen that already began speaking.
  static Future<void> stop({Object? owner}) async {
    if (owner != null && !identical(_activeOwner, owner)) return;
    _clearActive();
    try {
      await channel.invokeMethod<void>('stop');
    } on MissingPluginException {
      // Safe no-op on the web preview and tests.
    } on PlatformException {
      // Safe no-op if the platform engine cannot stop.
    }
  }

  static void _clearActive() {
    _activeUtteranceId = null;
    _activeOwner = null;
    _onComplete = null;
  }

  @visibleForTesting
  static void resetForTest() {
    _clearActive();
    _nextId = 0;
    _handlerRegistered = false;
    channel.setMethodCallHandler(null);
  }
}
