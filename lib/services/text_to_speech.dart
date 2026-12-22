import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// The speech engine behind [TextToSpeech]. Tests replace it with a fake.
abstract class SpeechEngine {
  /// Called with the id of an utterance that finished speaking or failed.
  abstract void Function(String id)? onDone;

  /// Starts speaking [text] as utterance [id], replacing any speech in
  /// progress. Returns `true` if the engine accepted it.
  Future<bool> speak(String id, String text);

  /// Stops any speech in progress.
  Future<void> stop();
}

/// Android's built-in text-to-speech, through the `flutter_tts` package.
///
/// The web preview stays silent (returns `false`), as decided in `plan.md`.
class FlutterTtsSpeechEngine implements SpeechEngine {
  /// Android's normal speaking rate is 1.0; GranPal speaks a little slower.
  /// `flutter_tts` doubles the value on Android, so 0.475 here is 0.95 there.
  static const speechRate = 0.475;

  FlutterTts? _tts;
  String? _currentId;

  /// Whether Android has begun speaking [_currentId].
  bool _started = false;

  @override
  void Function(String id)? onDone;

  Future<FlutterTts> _ready() async {
    final existing = _tts;
    if (existing != null) return existing;
    final tts = FlutterTts();
    tts.setStartHandler(() => _started = true);
    tts.setCompletionHandler(_finished);
    tts.setErrorHandler((_) => _finished());
    // Android also reports "cancelled" for a sentence that GranPal itself has
    // just stopped or replaced, and that report arrives when the next one is
    // already waiting. Only a sentence that has started counts as cut off
    // (for example by the screen reader), so its screen can start listening.
    tts.setCancelHandler(() {
      if (_started) _finished();
    });
    // US English, or any English voice when the US voice is missing.
    if (await tts.setLanguage('en-US') != 1) {
      await tts.setLanguage('en');
    }
    await tts.setSpeechRate(speechRate);
    return _tts = tts;
  }

  void _finished() {
    final id = _currentId;
    _currentId = null;
    _started = false;
    if (id != null) onDone?.call(id);
  }

  @override
  Future<bool> speak(String id, String text) async {
    if (kIsWeb) return false;
    final tts = await _ready();
    _currentId = id;
    _started = false;
    // Without awaitSpeakCompletion, flutter_tts flushes the queue, so a new
    // prompt replaces the one in progress. It returns 1 when Android accepts.
    final accepted = await tts.speak(text) == 1;
    if (!accepted && _currentId == id) _currentId = null;
    return accepted;
  }

  @override
  Future<void> stop() async {
    if (kIsWeb) return;
    _currentId = null;
    _started = false;
    await (await _ready()).stop();
  }
}

/// Speaks prompts aloud through Android's built-in text-to-speech engine.
///
/// When speech is unavailable (the web preview, tests without a fake
/// engine), [speak] returns `false` and [stop] does nothing.
abstract final class TextToSpeech {
  /// The engine in use. Tests replace it with a fake.
  @visibleForTesting
  static SpeechEngine engine = FlutterTtsSpeechEngine();

  static int _nextId = 0;
  static String? _activeUtteranceId;
  static Object? _activeOwner;
  static VoidCallback? _onComplete;

  static void _handleDone(String utteranceId) {
    if (utteranceId != _activeUtteranceId) return;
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

    final utteranceId = 'tts_${++_nextId}';
    _activeUtteranceId = utteranceId;
    _activeOwner = owner;
    _onComplete = onComplete;

    try {
      final speech = engine..onDone = _handleDone;
      final started = await speech.speak(utteranceId, trimmed);
      if (!started && _activeUtteranceId == utteranceId) {
        _clearActive();
      }
      return started;
    } on Exception {
      // MissingPluginException or PlatformException: no speech engine.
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
      await engine.stop();
    } on Exception {
      // Safe no-op when the engine is unavailable or cannot stop.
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
  }
}
