import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Callback for partial and final speech-to-text transcriptions.
typedef SpeechTranscriptCallback = void Function(
  String recognizedWords, {
  required bool isFinal,
});

/// Speech-to-text engine behind [SpeechRecognition]. Tests replace it with a
/// fake so tests never touch Android's microphone.
abstract class SpeechRecognitionEngine {
  /// Whether GranPal may already use the microphone (`true` where Android
  /// permissions do not exist, such as the web preview).
  Future<bool> hasPermission();

  /// Shows Android's microphone question if it is still needed. Returns
  /// `true` when GranPal can listen afterwards.
  Future<bool> requestPermission();

  /// Starts listening for an English utterance. Returns `true` if listening
  /// started, or `false` when the microphone / speech recognizer is unavailable
  /// or permission was denied. Set [allowPartialFallback] to `false` when
  /// an action requires a genuine final result from the recognizer.
  Future<bool> startListening({
    required SpeechTranscriptCallback onResult,
    VoidCallback? onNoMatch,
    void Function(String error)? onError,
    VoidCallback? onDone,
    Duration listenFor = const Duration(seconds: 12),
    Duration pauseFor = const Duration(seconds: 3),
    bool allowPartialFallback = true,
  });

  /// Stops listening and asks the recognizer to flush a final result.
  Future<void> stop();

  /// Cancels listening without delivering any further results.
  Future<void> cancel();
}

/// Android's built-in speech-to-text recognizer via the `speech_to_text`
/// package.
///
/// The web preview stays inactive (returns `false`), matching `plan.md`.
class PackageSpeechRecognitionEngine implements SpeechRecognitionEngine {
  static const String _defaultLocaleId = 'en_US';

  final SpeechToText _speech = SpeechToText();
  bool _initialized = false;
  Future<bool>? _initFuture;

  @override
  Future<bool> hasPermission() async => kIsWeb || await _speech.hasPermission;

  /// The package asks for the microphone while it initializes.
  @override
  Future<bool> requestPermission() => _ensureInitialized();

  int _listenSeq = 0;
  bool _sessionActive = false;
  bool _finalDelivered = false;
  bool _terminalNotified = false;
  bool _speechDetected = false;
  bool _allowPartialFallback = true;
  String _latestPartialWords = '';
  Duration _postSpeechPauseFor = const Duration(seconds: 3);
  Timer? _partialFlushTimer;
  Completer<bool>? _listenReady;

  SpeechTranscriptCallback? _onResult;
  VoidCallback? _onNoMatch;
  void Function(String error)? _onError;
  VoidCallback? _onDone;

  void _clearSessionCallbacks() {
    _reportListenReady(false);
    _listenReady = null;
    _partialFlushTimer?.cancel();
    _partialFlushTimer = null;
    _sessionActive = false;
    _onResult = null;
    _onNoMatch = null;
    _onError = null;
    _onDone = null;
  }

  void _reportListenReady(bool ready) {
    final pending = _listenReady;
    if (pending != null && !pending.isCompleted) pending.complete(ready);
  }

  void _emitNoMatchOnce(int seq) {
    if (seq != _listenSeq || _terminalNotified || _finalDelivered) return;
    _terminalNotified = true;
    _sessionActive = false;
    _partialFlushTimer?.cancel();
    _partialFlushTimer = null;
    _onNoMatch?.call();
  }

  void _finishWithoutFinal(int seq) {
    if (_finalDelivered || _terminalNotified) return;
    if (_allowPartialFallback && _latestPartialWords.isNotEmpty) {
      _finalDelivered = true;
      _onResult?.call(_latestPartialWords, isFinal: true);
    } else {
      _emitNoMatchOnce(seq);
    }
  }

  void _handleStatus(String status) {
    final seq = _listenSeq;
    if (!_sessionActive) return;

    if (status == SpeechToText.listeningStatus) {
      _reportListenReady(true);
    } else if (status == SpeechToText.doneStatus) {
      _reportListenReady(false);
      _partialFlushTimer?.cancel();
      _partialFlushTimer = null;
      _sessionActive = false;
      final done = _onDone;
      _finishWithoutFinal(seq);
      if (seq == _listenSeq) {
        done?.call();
      }
    } else if (status == SpeechToText.notListeningStatus &&
        !_finalDelivered &&
        !_terminalNotified) {
      _reportListenReady(false);
      // On Android, when partial results were received and speech ends without
      // a final onResults callback, speech_to_text emits `notListening` without
      // `done`. Give the platform a brief window to flush a final result, then
      // use the configured partial fallback, or signal no-match cleanly.
      _partialFlushTimer?.cancel();
      _partialFlushTimer = Timer(const Duration(milliseconds: 1200), () {
        if (seq != _listenSeq || !_sessionActive) return;
        _sessionActive = false;
        final done = _onDone;
        if (!_finalDelivered && !_terminalNotified) {
          _finishWithoutFinal(seq);
          if (seq == _listenSeq) {
            done?.call();
          }
        }
      });
    }
  }

  void _handleError(SpeechRecognitionError error) {
    final seq = _listenSeq;
    if (!_sessionActive || _terminalNotified || _finalDelivered) return;
    _reportListenReady(false);
    _partialFlushTimer?.cancel();
    _partialFlushTimer = null;
    _terminalNotified = true;
    _sessionActive = false;

    final msg = error.errorMsg;
    if (msg == 'error_no_match' || msg == 'error_speech_timeout') {
      _onNoMatch?.call();
    } else {
      _onError?.call(msg);
    }
    if (seq == _listenSeq) {
      _onDone?.call();
    }
  }

  Future<bool> _ensureInitialized() async {
    if (kIsWeb) return false;
    // Always re-bind listeners because SpeechToText.initialize() returns early
    // once _initWorked is true without updating its callbacks.
    _speech.statusListener = _handleStatus;
    _speech.errorListener = _handleError;
    if (_initialized && _speech.isAvailable) return true;

    final pending = _initFuture;
    if (pending != null) return pending;

    final future = _doInitialize();
    _initFuture = future;
    try {
      return await future;
    } finally {
      if (identical(_initFuture, future)) {
        _initFuture = null;
      }
    }
  }

  Future<bool> _doInitialize() async {
    try {
      // Do NOT call `_speech.locales()`: on Android API 33–37 its native
      // plugin leaves the MethodChannel result unresolved when on-device
      // recognition support is unavailable or errors. Passing `en_US` directly
      // works across Android API 24–37 (SpeechToTextPlugin converts it to
      // `en-US` for RecognizerIntent.EXTRA_LANGUAGE).
      _initialized = await _speech.initialize(
        onStatus: _handleStatus,
        onError: _handleError,
        // The package also promotes partial words to final by default.
        // Disable that promotion so the per-session fallback below is the
        // only one, and E3 can reliably require a device final result.
        finalTimeout: Duration.zero,
        options: [SpeechToText.androidNoBluetooth],
      );
      return _initialized;
    } on Exception {
      _initialized = false;
      return false;
    }
  }

  @override
  Future<bool> startListening({
    required SpeechTranscriptCallback onResult,
    VoidCallback? onNoMatch,
    void Function(String error)? onError,
    VoidCallback? onDone,
    Duration listenFor = const Duration(seconds: 12),
    Duration pauseFor = const Duration(seconds: 3),
    bool allowPartialFallback = true,
  }) async {
    if (kIsWeb) return false;

    // Clear callbacks BEFORE cancelling any prior session so stale native
    // `doneNoResult` callbacks cannot fire into the new session.
    final seq = ++_listenSeq;
    _clearSessionCallbacks();

    if (!await _ensureInitialized()) return false;
    if (seq != _listenSeq) return false;

    if (_speech.isListening) {
      try {
        await _speech.cancel();
      } on Exception {
        // Proceed with starting the fresh session.
      }
    }
    if (seq != _listenSeq) return false;

    _onResult = onResult;
    _onNoMatch = onNoMatch;
    _onError = onError;
    _onDone = onDone;
    _finalDelivered = false;
    _terminalNotified = false;
    _speechDetected = false;
    _allowPartialFallback = allowPartialFallback;
    _latestPartialWords = '';
    _postSpeechPauseFor = pauseFor;
    _sessionActive = true;
    final ready = allowPartialFallback ? null : Completer<bool>();
    _listenReady = ready;

    try {
      // In speech_to_text 7.5.0, `pauseFor` starts counting from listen start
      // before any words are spoken. Start with `pauseFor: listenFor` so the
      // older adult has the full window to begin speaking, then shorten to
      // `pauseFor` via `changePauseFor` once the first words arrive.
      await _speech.listen(
        onResult: (result) {
          if (seq != _listenSeq || !_sessionActive || _finalDelivered) return;
          _reportListenReady(true); // A result also proves the device listened.
          final words = result.recognizedWords.trim();
          if (words.isNotEmpty) {
            _latestPartialWords = words;
            if (!_speechDetected) {
              _speechDetected = true;
              if (_postSpeechPauseFor < listenFor && _speech.isListening) {
                try {
                  _speech.changePauseFor(_postSpeechPauseFor);
                } on Exception {
                  // Ignore if recognizer transitioned out of listening.
                }
              }
            }
          }
          if (result.finalResult) {
            _partialFlushTimer?.cancel();
            _partialFlushTimer = null;
            _sessionActive = false;
            if (words.isEmpty) {
              _emitNoMatchOnce(seq);
            } else {
              _finalDelivered = true;
              onResult(words, isFinal: true);
            }
          } else {
            onResult(words, isFinal: false);
          }
        },
        listenOptions: SpeechListenOptions(
          listenMode: ListenMode.confirmation,
          partialResults: true,
          cancelOnError: true,
          listenFor: listenFor,
          pauseFor: listenFor,
          localeId: _defaultLocaleId,
        ),
      );
      if (ready != null) {
        // The plugin's listen() returns void even if Android rejected the
        // request. Require the device's listening status in strict sessions.
        if (_speech.isListening) _reportListenReady(true);
        final listening = await ready.future.timeout(
          const Duration(seconds: 1),
          onTimeout: () => false,
        );
        if (!listening && seq == _listenSeq) await cancel();
        return listening && seq == _listenSeq;
      }
      return true;
    } on Exception {
      if (seq == _listenSeq) _clearSessionCallbacks();
      return false;
    }
  }

  @override
  Future<void> stop() async {
    if (kIsWeb || !_initialized) return;
    try {
      await _speech.stop();
    } on Exception {
      // Safe no-op if recognizer already stopped.
    }
  }

  @override
  Future<void> cancel() async {
    _listenSeq++;
    _clearSessionCallbacks();
    if (kIsWeb || !_initialized) return;
    try {
      await _speech.cancel();
    } on Exception {
      // Safe no-op if recognizer already cancelled.
    }
  }
}

/// Thin wrapper around Android speech-to-text for E3, E2, and E4.
///
/// Ownership works like [TextToSpeech]: passing `owner: this` guarantees an
/// outgoing screen's `dispose()` never cancels a newer screen's microphone
/// session.
abstract final class SpeechRecognition {
  /// Active engine. Tests replace this with a fake.
  @visibleForTesting
  static SpeechRecognitionEngine engine = PackageSpeechRecognitionEngine();

  static int _sessionSeq = 0;
  static Object? _activeOwner;

  /// The one speech error that trying again cannot solve. Others (network,
  /// recognizer busy) may pass, so screens retry a limited number of times.
  static const String permissionError = 'error_permission';

  /// Whether the microphone is already allowed.
  static Future<bool> hasPermission() async {
    try {
      return await engine.hasPermission();
    } on Exception {
      return false;
    }
  }

  /// Asks Android for the microphone if it is not allowed yet.
  static Future<bool> requestPermission() async {
    try {
      return await engine.requestPermission();
    } on Exception {
      return false;
    }
  }

  /// Starts listening for spoken words.
  ///
  /// Returns `true` when Android started listening, or `false` on unsupported
  /// platforms (web preview, tests without a fake) or when microphone
  /// permission / recognition is unavailable.
  ///
  /// Android's microphone question appears only with [askPermission] (E3), so
  /// it never covers a fall check (E2) or a reminder (E4).
  static Future<bool> startListening({
    required SpeechTranscriptCallback onResult,
    VoidCallback? onNoMatch,
    void Function(String error)? onError,
    VoidCallback? onDone,
    Object? owner,
    bool askPermission = false,
    Duration listenFor = const Duration(seconds: 12),
    Duration pauseFor = const Duration(seconds: 3),
    bool allowPartialFallback = true,
  }) async {
    final session = ++_sessionSeq;
    _activeOwner = owner;

    try {
      await engine.cancel();
    } on Exception {
      // Continue attempting to start cleanly.
    }
    if (session != _sessionSeq) return false;
    if (!askPermission && !await hasPermission()) {
      if (session == _sessionSeq) _activeOwner = null;
      return false;
    }
    if (session != _sessionSeq) return false;

    var finalSeen = false;
    var terminalSeen = false;
    try {
      final started = await engine.startListening(
        onResult: (words, {required isFinal}) {
          if (session != _sessionSeq) return;
          if (isFinal) {
            if (words.trim().isEmpty) {
              if (!terminalSeen && !finalSeen) {
                terminalSeen = true;
                onNoMatch?.call();
              }
              return;
            }
            finalSeen = true;
          }
          onResult(words, isFinal: isFinal);
        },
        onNoMatch: () {
          if (session != _sessionSeq || terminalSeen || finalSeen) return;
          terminalSeen = true;
          onNoMatch?.call();
        },
        onError: (error) {
          if (session != _sessionSeq || terminalSeen || finalSeen) return;
          terminalSeen = true;
          onError?.call(error);
        },
        onDone: () {
          if (session != _sessionSeq) return;
          // Defensive fallback: if an engine finishes silently with `done` and
          // neither a final transcript nor an error/noMatch was delivered, map
          // it to `onNoMatch` so listening UIs never freeze on "Listening…".
          if (!finalSeen && !terminalSeen) {
            terminalSeen = true;
            onNoMatch?.call();
          }
          if (session == _sessionSeq) {
            onDone?.call();
          }
        },
        listenFor: listenFor,
        pauseFor: pauseFor,
        allowPartialFallback: allowPartialFallback,
      );
      if (session != _sessionSeq) {
        if (started) {
          try {
            await engine.cancel();
          } on Exception {
            // Ignored on stale session cleanup.
          }
        }
        return false;
      }
      if (!started) _activeOwner = null;
      return started;
    } on Exception {
      if (session == _sessionSeq) _activeOwner = null;
      return false;
    }
  }

  /// Stops active listening cleanly (allowing a final transcript to flush).
  static Future<void> stop({Object? owner}) async {
    if (owner != null && !identical(_activeOwner, owner)) return;
    _activeOwner = null;
    try {
      await engine.stop();
    } on Exception {
      // Safe no-op.
    }
  }

  /// Cancels active listening immediately without further callbacks.
  static Future<void> cancel({Object? owner}) async {
    if (owner != null && !identical(_activeOwner, owner)) return;
    _sessionSeq++;
    _activeOwner = null;
    try {
      await engine.cancel();
    } on Exception {
      // Safe no-op.
    }
  }

  @visibleForTesting
  static void resetForTest() {
    _sessionSeq = 0;
    _activeOwner = null;
  }
}
