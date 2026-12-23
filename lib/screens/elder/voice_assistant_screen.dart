import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../../services/route_observer.dart';
import '../../services/speech_recognition.dart';
import '../../services/text_to_speech.dart';
import '../../services/voice_intent_classifier.dart';
import '../../theme/theme.dart';
import '../../widgets/atoms/granpal_action_button.dart';
import '../../widgets/molecules/granpal_text_field.dart';
import '../../widgets/molecules/granpal_voice_hints.dart';
import '../../widgets/molecules/granpal_voice_indicator.dart';
import '../../widgets/organisms/granpal_action_dialog.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';
import '../../widgets/templates/granpal_actions_layout.dart';

/// Outcome returned when E3 closes.
enum VoiceAssistantOutcome { cancelled, confirmOk, sendSos }

enum _SosVoicePhase { clarification, countdown }

/// E3 Voice assistant (Figma 182:6714, processing states 182:7280 & 182:7325).
///
/// Pipeline (F3, Axis 1 ML): Android speech-to-text -> bundled on-device intent
/// classifier ([VoiceIntentClassifier]) -> app action -> spoken reply.
///
/// Safety rules:
/// * A clear spoken SOS starts a cancellable five-second countdown. Ambiguous
///   requests need a spoken clarification. Incomplete transcripts never send.
/// * Typed requests, suggestion chips, and the Send SOS button still ask for
///   confirmation first; cancelling sends nothing.
/// * The top-bar keyboard action lets Grandpa (or a tester on web/no-mic
///   devices) type any phrase directly into the bundled classifier.
class VoiceAssistantScreen extends StatefulWidget {
  const VoiceAssistantScreen({
    super.key,
    required this.repository,
    required this.onCallFamily,
    this.processingDelay = const Duration(milliseconds: 450),
  });

  /// Spoken greeting read aloud on entry when C8 **Voice prompts** is enabled.
  static const String spokenGreeting = 'How can I help?';

  final GranPalRepository repository;
  final Future<void> Function(BuildContext context, Caregiver caregiver)
  onCallFamily;

  /// Short pause showing Figma's `Processing…` state before acting.
  final Duration processingDelay;

  @override
  State<VoiceAssistantScreen> createState() => _VoiceAssistantScreenState();
}

class _VoiceAssistantScreenState extends State<VoiceAssistantScreen>
    with RouteAware {
  static const String _micUnavailableHint =
      'Microphone unavailable — tap a phrase, type, or use the buttons below.';
  static const int _maxSilentRetries = 2;
  static const int _sosCountdownSeconds = 5;

  VoiceIndicatorState _indicatorState = VoiceIndicatorState.listening;
  String? _heardPhrase;
  String? _statusMessage;
  bool _micUnavailable = false;
  bool _canRetryListen = false;
  bool _busy = false;
  bool _coveredByPage = false;
  bool _subscribedToObserver = false;
  int _actionSeq = 0;
  int _silentRetries = 0;
  Timer? _relistenTimer;
  Timer? _sosTimer;
  _SosVoicePhase? _sosVoicePhase;
  int _sosSecondsRemaining = 0;
  int _sosRetries = 0;
  bool _sosListening = false;
  late final AppLifecycleListener _lifecycle;
  bool _appPaused = false;

  bool get _voicePromptsEnabled =>
      widget.repository.settings.voicePromptsEnabled;

  bool get _hasConnectedFamily => widget.repository.activeElderCaregivers.any(
    (caregiver) => !caregiver.isPendingInvitation,
  );

  bool get _isCurrentRoute =>
      mounted && !_coveredByPage && ModalRoute.of(context)?.isCurrent == true;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onPause: _onAppPaused,
      onResume: _onAppResumed,
    );
    unawaited(_beginSession());
  }

  /// Whether E3 listens by itself after returning to it. While "Listen again"
  /// is shown (for example after a call), Grandpa decides when to speak.
  bool get _resumesListening =>
      _isCurrentRoute && !_busy && !_micUnavailable && !_canRetryListen;

  /// Another app is in front (for example the phone call): the microphone
  /// must not stay on.
  void _onAppPaused() {
    _appPaused = true;
    _relistenTimer?.cancel();
    unawaited(SpeechRecognition.cancel(owner: this));
    if (_sosVoicePhase == _SosVoicePhase.clarification) {
      unawaited(_finishVoiceSosWithoutAlert('No SOS was sent.'));
    } else if (_sosVoicePhase == _SosVoicePhase.countdown) {
      _sosListening = false;
    }
    if (_resumesListening) {
      // Stop the greeting too, or GranPal would hear itself after returning.
      unawaited(TextToSpeech.stop(owner: this));
    }
  }

  void _onAppResumed() {
    if (!_appPaused) return;
    _appPaused = false;
    if (_sosVoicePhase == _SosVoicePhase.countdown &&
        _sosSecondsRemaining > 0) {
      unawaited(_listenForPendingSos(_actionSeq));
      return;
    }
    if (_resumesListening) {
      _silentRetries = 0;
      unawaited(_startListening());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_subscribedToObserver) {
      final route = ModalRoute.of(context);
      if (route is PageRoute<void>) {
        granPalRouteObserver.subscribe(this, route);
        _subscribedToObserver = true;
      }
    }
  }

  @override
  void didPushNext() {
    // Another full-screen page (for example E2 Fall Check) pushed over E3:
    // stop mic, speech, timers, and any pending processing delay so hidden E3
    // can never steal the microphone or pop the wrong route.
    _coveredByPage = true;
    _actionSeq++;
    _relistenTimer?.cancel();
    _clearVoiceSos();
    unawaited(SpeechRecognition.cancel(owner: this));
    unawaited(TextToSpeech.stop(owner: this));
    if (_busy && mounted) {
      setState(() {
        _busy = false;
        _indicatorState = VoiceIndicatorState.listening;
        _statusMessage = null;
      });
    }
  }

  @override
  void didPopNext() {
    // Returning to E3 after a covering page (e.g. E2 answered "I'm OK") closed.
    _coveredByPage = false;
    if (mounted && !_busy && !_micUnavailable) {
      _silentRetries = 0;
      unawaited(_startListening());
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    if (_subscribedToObserver) {
      granPalRouteObserver.unsubscribe(this);
    }
    _actionSeq++;
    _relistenTimer?.cancel();
    _clearVoiceSos();
    unawaited(SpeechRecognition.cancel(owner: this));
    unawaited(TextToSpeech.stop(owner: this));
    super.dispose();
  }

  Future<void> _beginSession() async {
    if (_voicePromptsEnabled) {
      final spoken = await TextToSpeech.speak(
        VoiceAssistantScreen.spokenGreeting,
        owner: this,
        onComplete: () {
          if (_isCurrentRoute && !_busy) unawaited(_startListening());
        },
      );
      if (spoken) return;
    }
    if (mounted && !_coveredByPage && !_busy) {
      await _startListening();
    }
  }

  Future<void> _startListening({bool keepNotUnderstood = false}) async {
    _relistenTimer?.cancel();
    if (!mounted || _appPaused || _coveredByPage || _busy) return;
    if (!keepNotUnderstood) {
      setState(() {
        _indicatorState = VoiceIndicatorState.listening;
        _canRetryListen = false;
      });
    }

    final started = await SpeechRecognition.startListening(
      owner: this,
      askPermission: true,
      allowPartialFallback: false,
      onResult: _onSpeechResult,
      onNoMatch: _onSpeechNoMatch,
      onError: _onSpeechError,
    );
    if (!mounted || _appPaused || _coveredByPage || _busy) {
      if (started) unawaited(SpeechRecognition.cancel(owner: this));
      return;
    }
    if (!started) {
      setState(() {
        _micUnavailable = true;
        _canRetryListen = false;
        _statusMessage ??= _micUnavailableHint;
      });
    } else if (_micUnavailable) {
      setState(() => _micUnavailable = false);
    }
  }

  void _onSpeechResult(String words, {required bool isFinal}) {
    if (_appPaused || !_isCurrentRoute || _busy) return;
    final trimmed = words.trim();
    if (trimmed.isEmpty) return;
    _silentRetries = 0;
    if (!isFinal) {
      setState(() {
        _indicatorState = VoiceIndicatorState.listening;
        _heardPhrase = trimmed;
        _statusMessage = null;
        _canRetryListen = false;
      });
      return;
    }
    unawaited(_processPhrase(trimmed, spoken: true));
  }

  void _onSpeechNoMatch() => _retryListening(
    'Didn’t catch that. Speak again, tap a phrase, or use the buttons below.',
  );

  /// Shows [message] and listens again; after a few silent tries it stops and
  /// offers "Listen again".
  void _retryListening(String message) {
    if (!_isCurrentRoute || _busy) return;
    _silentRetries++;
    final capped = _silentRetries >= _maxSilentRetries;
    setState(() {
      _indicatorState = VoiceIndicatorState.notUnderstood;
      _statusMessage = message;
      _canRetryListen = capped;
    });
    if (!capped) {
      _scheduleRelisten(keepNotUnderstood: true);
    }
  }

  void _onSpeechError(String error) {
    if (error != SpeechRecognition.permissionError) {
      _retryListening(
        'I can’t listen right now. Tap a phrase, type, or use the buttons below.',
      );
      return;
    }
    if (!_isCurrentRoute || _busy) return;
    setState(() {
      _micUnavailable = true;
      _indicatorState = VoiceIndicatorState.listening;
      _canRetryListen = false;
      _statusMessage = 'Microphone permission is off — tap a phrase, type, or use the buttons below.';
    });
  }

  void _scheduleRelisten({bool keepNotUnderstood = false}) {
    _relistenTimer?.cancel();
    _relistenTimer = Timer(const Duration(milliseconds: 1200), () {
      if (_isCurrentRoute && !_busy && !_micUnavailable) {
        unawaited(_startListening(keepNotUnderstood: keepNotUnderstood));
      }
    });
  }

  Future<void> _processPhrase(String rawPhrase, {bool spoken = false}) async {
    final trimmed = rawPhrase.trim();
    if (trimmed.isEmpty || _busy || !_isCurrentRoute) return;

    final seq = ++_actionSeq;
    _relistenTimer?.cancel();
    setState(() {
      _busy = true;
      _indicatorState = VoiceIndicatorState.processing;
      _heardPhrase = trimmed;
      _statusMessage = null;
      _canRetryListen = false;
    });
    await SpeechRecognition.cancel(owner: this);
    await TextToSpeech.stop(owner: this);
    if (!_isCurrentRoute || seq != _actionSeq) return;

    final prediction = VoiceIntentClassifier.classify(trimmed);
    if (widget.processingDelay > Duration.zero) {
      await Future<void>.delayed(widget.processingDelay);
    }
    if (!mounted || !_isCurrentRoute || seq != _actionSeq) return;

    switch (prediction.intent) {
      case VoiceIntent.sendSos:
        if (spoken) {
          if (VoiceIntentClassifier.isClearSos(trimmed)) {
            await _beginVoiceSos(_SosVoicePhase.countdown);
          } else {
            await _beginVoiceSos(_SosVoicePhase.clarification);
          }
        } else {
          await _confirmAndSendSos(seq: seq);
        }
      case VoiceIntent.callFamily:
        await _executeCallFamily(seq: seq);
      case VoiceIntent.confirmOk when VoiceIntentClassifier.isClearOk(trimmed):
        if (_voicePromptsEnabled) {
          // "I'm fine" does not cancel an open SOS: E1 has View active SOS,
          // where Grandpa confirms the cancellation.
          final sosOpen = widget.repository.activeEmergencyAlert != null;
          // owner: null so dispose() does not cut off the closing reply.
          unawaited(
            TextToSpeech.speak(
              sosOpen
                  ? 'Your SOS is still open. To cancel it, tap View active SOS.'
                  : 'Glad you’re okay. Returning home.',
            ),
          );
        }
        Navigator.of(context).pop(VoiceAssistantOutcome.confirmOk);
      case VoiceIntent.confirmOk:
      case VoiceIntent.unknown:
        setState(() {
          _busy = false;
          _indicatorState = VoiceIndicatorState.notUnderstood;
          _statusMessage = 'Sorry, I didn’t understand that. Try again or tap a button below.';
          _canRetryListen = !_micUnavailable;
        });
        if (_voicePromptsEnabled) {
          final spoken = await TextToSpeech.speak(
            'Sorry, I didn’t understand that. Please repeat.',
            owner: this,
            onComplete: () {
              if (_isCurrentRoute && !_busy && !_micUnavailable) {
                _scheduleRelisten(keepNotUnderstood: true);
              }
            },
          );
          if (spoken) return;
        }
        if (_isCurrentRoute && !_busy && !_micUnavailable) {
          _scheduleRelisten(keepNotUnderstood: true);
        }
    }
  }

  bool _voiceSosCurrent(int seq, _SosVoicePhase phase) =>
      _isCurrentRoute && seq == _actionSeq && _sosVoicePhase == phase;

  void _clearVoiceSos() {
    _sosTimer?.cancel();
    _sosTimer = null;
    _sosVoicePhase = null;
    _sosSecondsRemaining = 0;
    _sosListening = false;
  }

  Future<void> _beginVoiceSos(_SosVoicePhase phase) async {
    if (!_isCurrentRoute) return;
    if (phase == _SosVoicePhase.countdown &&
        widget.repository.activeEmergencyAlert != null) {
      _clearVoiceSos();
      unawaited(SpeechRecognition.cancel(owner: this));
      _sendSos();
      return;
    }

    final seq = ++_actionSeq;
    _relistenTimer?.cancel();
    _clearVoiceSos();
    _sosVoicePhase = phase;
    _sosRetries = 0;
    final countdown = phase == _SosVoicePhase.countdown;
    final prompt = countdown
        ? 'Sending SOS in five seconds. Say cancel to stop.'
        : 'Do you need emergency help? Say yes or no.';
    setState(() {
      _busy = true;
      _indicatorState = VoiceIndicatorState.processing;
      _statusMessage = prompt;
    });
    await SpeechRecognition.cancel(owner: this);
    await TextToSpeech.stop(owner: this);
    if (!_voiceSosCurrent(seq, phase)) return;

    // Wait until the spoken prompt ends before listening. The timeout keeps a
    // stalled TTS engine from preventing an already requested SOS altogether.
    var started = false;
    Future<void> start() async {
      if (started || !_voiceSosCurrent(seq, phase)) return;
      started = true;
      _sosTimer?.cancel();
      await TextToSpeech.stop(owner: this)
          .timeout(const Duration(seconds: 1), onTimeout: () {});
      if (!_voiceSosCurrent(seq, phase)) return;
      final listening = await _listenForPendingSos(seq);
      if (!_voiceSosCurrent(seq, phase)) return;
      if (countdown) {
        _startSosCountdown(seq);
      } else if (listening) {
        _sosTimer = Timer(const Duration(seconds: 10), () {
          if (_voiceSosCurrent(seq, phase)) {
            unawaited(_finishVoiceSosWithoutAlert('No SOS was sent.'));
          }
        });
      } else {
        await _finishVoiceSosWithoutAlert('No SOS was sent.');
      }
    }

    _sosTimer = Timer(const Duration(seconds: 8), () => unawaited(start()));
    if (_voicePromptsEnabled) {
      final spoken = await TextToSpeech.speak(
        prompt,
        owner: this,
        onComplete: () => unawaited(start()),
      );
      if (spoken) return;
    }
    await start();
  }

  Future<bool> _listenForPendingSos(int seq) async {
    final phase = _sosVoicePhase;
    if (phase == null || !_voiceSosCurrent(seq, phase) || _appPaused) {
      return false;
    }
    final countdown = phase == _SosVoicePhase.countdown;
    final listenFor = Duration(
      seconds: countdown
          ? (_sosSecondsRemaining > 0
                ? _sosSecondsRemaining + 1
                : _sosCountdownSeconds + 1)
          : 10,
    );
    final listening =
        await SpeechRecognition.startListening(
          owner: this,
          allowPartialFallback: false,
          listenFor: listenFor,
          pauseFor: const Duration(milliseconds: 600),
          onResult: (words, {required isFinal}) {
            if (!isFinal || !_voiceSosCurrent(seq, phase)) return;
            if (VoiceIntentClassifier.isSosCancellation(words)) {
              unawaited(
                _finishVoiceSosWithoutAlert('SOS cancelled. Nothing was sent.'),
              );
            } else if (!countdown) {
              if (VoiceIntentClassifier.confirmsSos(words)) {
                unawaited(_beginVoiceSos(_SosVoicePhase.countdown));
              } else {
                unawaited(
                  _finishVoiceSosWithoutAlert(
                    'No SOS was sent. Please repeat your request.',
                  ),
                );
              }
            } else {
              _retrySosCancellationListener(seq);
            }
          },
          onNoMatch: () => _pendingSosSpeechEnded(seq, phase),
          onError: (_) => _pendingSosSpeechEnded(seq, phase),
        ).timeout(
          const Duration(seconds: 3),
          onTimeout: () {
            unawaited(SpeechRecognition.cancel(owner: this));
            return false;
          },
        );
    if (!_voiceSosCurrent(seq, phase) || _appPaused) return false;
    _sosListening = listening;
    return listening;
  }

  void _pendingSosSpeechEnded(int seq, _SosVoicePhase phase) {
    if (!_voiceSosCurrent(seq, phase)) return;
    if (phase == _SosVoicePhase.clarification) {
      unawaited(
        _finishVoiceSosWithoutAlert(
          'No SOS was sent. Please repeat your request.',
        ),
      );
    } else {
      _retrySosCancellationListener(seq);
    }
  }

  void _retrySosCancellationListener(int seq) {
    _sosListening = false;
    if (!_voiceSosCurrent(seq, _SosVoicePhase.countdown) ||
        _appPaused ||
        _sosSecondsRemaining <= 1 ||
        _sosRetries >= 2) {
      return;
    }
    _sosRetries++;
    _relistenTimer?.cancel();
    _relistenTimer = Timer(const Duration(milliseconds: 250), () {
      unawaited(_listenForPendingSos(seq));
    });
  }

  void _startSosCountdown(int seq) {
    // If the microphone failed, still send the clearly requested SOS after
    // five seconds; the on-screen Cancel button remains available.
    _sosSecondsRemaining = _sosCountdownSeconds;
    _showSosCountdown();
    _sosTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!_voiceSosCurrent(seq, _SosVoicePhase.countdown)) {
        timer.cancel();
        return;
      }
      _sosSecondsRemaining = _sosCountdownSeconds - timer.tick;
      if (_sosSecondsRemaining <= 0) {
        _clearVoiceSos();
        _relistenTimer?.cancel();
        unawaited(SpeechRecognition.cancel(owner: this));
        _sendSos();
      } else {
        _showSosCountdown();
      }
    });
  }

  void _showSosCountdown() {
    final seconds = _sosSecondsRemaining;
    final cancel = _sosListening
        ? 'Say cancel or tap Cancel.'
        : 'Tap Cancel to stop.';
    setState(() {
      _statusMessage =
          'Sending SOS in $seconds ${seconds == 1 ? 'second' : 'seconds'}. $cancel';
    });
  }

  Future<void> _finishVoiceSosWithoutAlert(String message) async {
    final seq = ++_actionSeq;
    _clearVoiceSos();
    _relistenTimer?.cancel();
    setState(() {
      _busy = false;
      _indicatorState = VoiceIndicatorState.notUnderstood;
      _statusMessage = message;
      _canRetryListen = !_micUnavailable;
    });
    await SpeechRecognition.cancel(owner: this);
    await TextToSpeech.stop(owner: this);
    if (!_isCurrentRoute || _appPaused || seq != _actionSeq) return;
    void resumeListening() {
      if (_isCurrentRoute &&
          !_appPaused &&
          !_busy &&
          !_micUnavailable &&
          seq == _actionSeq) {
        unawaited(_startListening());
      }
    }

    if (_voicePromptsEnabled) {
      final spoken = await TextToSpeech.speak(
        message,
        owner: this,
        onComplete: resumeListening,
      );
      if (spoken) return;
    }
    resumeListening();
  }

  Future<void> _confirmAndSendSos({int? seq}) async {
    if (seq == null && (_busy || !_isCurrentRoute)) return;
    final activeSeq = seq ?? ++_actionSeq;
    _relistenTimer?.cancel();
    setState(() {
      _busy = true;
      if (seq == null) _heardPhrase = null;
      _canRetryListen = false;
    });
    await SpeechRecognition.cancel(owner: this);
    await TextToSpeech.stop(owner: this);
    if (!mounted || !_isCurrentRoute || activeSeq != _actionSeq) return;

    final title = _hasConnectedFamily
        ? 'Send SOS to ${widget.repository.activeCaregiversSummary}?'
        : 'Send SOS?';

    if (_voicePromptsEnabled) {
      unawaited(TextToSpeech.speak(title, owner: this));
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => GranPalActionDialog<bool>(
        title: title,
        message: 'GranPal will alert your family and share your location.',
        elderSized: true,
        choices: const [
          (label: 'Send SOS', value: true),
          (label: 'Cancel', value: false),
        ],
      ),
    );
    if (!mounted || _coveredByPage || activeSeq != _actionSeq) return;

    await TextToSpeech.stop(owner: this);
    if (!mounted || !_isCurrentRoute || activeSeq != _actionSeq) return;

    if (confirmed == true) {
      _sendSos();
      return;
    }

    setState(() {
      _busy = false;
      _indicatorState = VoiceIndicatorState.listening;
      _statusMessage = _micUnavailable
          ? 'SOS cancelled. Nothing was sent. $_micUnavailableHint'
          : 'SOS cancelled. Nothing was sent.';
    });
    if (_voicePromptsEnabled) {
      final spoken = await TextToSpeech.speak(
        'Okay, SOS cancelled.',
        owner: this,
        onComplete: () {
          if (_isCurrentRoute && !_busy && !_micUnavailable) {
            unawaited(_startListening());
          }
        },
      );
      if (spoken) return;
    }
    if (_isCurrentRoute && !_busy && !_micUnavailable) {
      await _startListening();
    }
  }

  void _sendSos() {
    if (_voicePromptsEnabled) {
      // owner: null so dispose() does not silence the handoff to E5.
      unawaited(
        TextToSpeech.speak(
          widget.repository.activeEmergencyAlert != null
              ? 'Your SOS is already open.'
              : 'Sending SOS alert now.',
        ),
      );
    }
    Navigator.of(context).pop(VoiceAssistantOutcome.sendSos);
  }

  Future<void> _executeCallFamily({int? seq}) async {
    if (seq == null && (_busy || !_isCurrentRoute)) return;
    final activeSeq = seq ?? ++_actionSeq;
    _relistenTimer?.cancel();
    setState(() {
      _busy = true;
      if (seq == null) _heardPhrase = null;
      _canRetryListen = false;
    });
    await SpeechRecognition.cancel(owner: this);
    await TextToSpeech.stop(owner: this);
    if (!mounted || !_isCurrentRoute || activeSeq != _actionSeq) return;

    final caregiver = widget.repository.primaryCaregiver;
    if (caregiver == null || caregiver.phoneNumber == null) {
      setState(() {
        _busy = false;
        _indicatorState = VoiceIndicatorState.notUnderstood;
        _statusMessage = 'No family phone number is saved.';
      });
      if (_voicePromptsEnabled) {
        unawaited(
          TextToSpeech.speak('No family phone number is saved.', owner: this),
        );
      }
      return;
    }

    if (_voicePromptsEnabled) {
      unawaited(TextToSpeech.speak('Calling ${caregiver.name}.', owner: this));
    }
    var callSucceeded = false;
    try {
      await widget.onCallFamily(context, caregiver);
      callSucceeded = true;
    } finally {
      if (mounted && activeSeq == _actionSeq) {
        setState(() {
          _busy = false;
          // No listening during the call: GranPal would hear itself say
          // "Calling Maria" and dial again. "Listen again" restarts it.
          _indicatorState = VoiceIndicatorState.unavailable;
          _canRetryListen = !_micUnavailable;
          _statusMessage = _micUnavailable
              ? (callSucceeded
                    ? 'Calling ${caregiver.name}. $_micUnavailableHint'
                    : _micUnavailableHint)
              : (callSucceeded ? 'Calling ${caregiver.name}.' : _statusMessage);
        });
      }
    }
  }

  Future<void> _openTypePhraseDialog() async {
    if (_busy || !_isCurrentRoute) return;
    final seq = ++_actionSeq;
    _relistenTimer?.cancel();
    setState(() {
      _busy = true;
      _canRetryListen = false;
    });
    await SpeechRecognition.cancel(owner: this);
    await TextToSpeech.stop(owner: this);
    if (!mounted || !_isCurrentRoute || seq != _actionSeq) return;

    String? typed;
    try {
      typed = await showDialog<String>(
        context: context,
        builder: (_) => const _TypePhraseDialog(),
      );
    } finally {
      if (mounted && seq == _actionSeq) {
        setState(() => _busy = false);
      }
    }
    if (!_isCurrentRoute || seq != _actionSeq) return;

    if (typed != null && typed.trim().isNotEmpty) {
      await _processPhrase(typed);
    } else if (!_micUnavailable) {
      await _startListening();
    }
  }

  void _cancelScreen() {
    if (_sosVoicePhase != null) {
      unawaited(
        _finishVoiceSosWithoutAlert('SOS cancelled. Nothing was sent.'),
      );
      return;
    }
    _actionSeq++;
    _relistenTimer?.cancel();
    unawaited(SpeechRecognition.cancel(owner: this));
    unawaited(TextToSpeech.stop(owner: this));
    if (ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop(VoiceAssistantOutcome.cancelled);
    }
  }

  @override
  Widget build(BuildContext context) {
    final caregiver = widget.repository.primaryCaregiver;
    final canCall = !_busy && caregiver?.phoneNumber != null;

    return Scaffold(
      appBar: GranPalTopAppBar.subpage(
        title: 'Voice assistant',
        actions: [
          IconButton(
            icon: const Icon(Icons.keyboard_outlined),
            tooltip: 'Type a phrase',
            onPressed: _busy ? null : _openTypePhraseDialog,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: GranPalActionsLayout(
          fixActions: false,
          contentGap: GranPalSpacing.space24,
          content: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: const Text(
                    'How can I help?',
                    textAlign: TextAlign.center,
                    style: GranPalTextStyles.headline,
                  ),
                ),
                const SizedBox(height: GranPalSpacing.space16),
                Center(
                  child: GranPalVoiceIndicator(
                    state:
                        _micUnavailable &&
                            _indicatorState == VoiceIndicatorState.listening
                        ? VoiceIndicatorState.unavailable
                        : _indicatorState,
                  ),
                ),
                if (_heardPhrase != null) ...[
                  const SizedBox(height: GranPalSpacing.space12),
                  Text(
                    '“$_heardPhrase”',
                    textAlign: TextAlign.center,
                    style: GranPalTextStyles.bodyLarge.copyWith(
                      color: GranPalColors.textPrimary,
                    ),
                  ),
                ],
                if (_statusMessage != null) ...[
                  const SizedBox(height: GranPalSpacing.space8),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _statusMessage!,
                      textAlign: TextAlign.center,
                      style: GranPalTextStyles.bodyDefault.copyWith(
                        color: GranPalColors.textSecondary,
                      ),
                    ),
                  ),
                ],
                if (_canRetryListen && !_busy) ...[
                  const SizedBox(height: GranPalSpacing.space8),
                  Center(
                    child: TextButton.icon(
                      onPressed: () {
                        _silentRetries = 0;
                        unawaited(_startListening());
                      },
                      icon: const Icon(Icons.mic_none, size: 20),
                      label: const Text('Listen again'),
                    ),
                  ),
                ],
              ],
            ),
            GranPalVoiceHints(
              options: GranPalDemoConstants.voiceAssistantOptions,
              onOptionSelected: _busy
                  ? null
                  : (option) => unawaited(_processPhrase(option.phrase)),
            ),
          ],
          actions: [
            GranPalActionButton(
              label: 'Call family',
              icon: Icons.call_outlined,
              style: ActionButtonStyle.secondary,
              size: ActionButtonSize.large,
              onPressed: canCall ? () => unawaited(_executeCallFamily()) : null,
            ),
            GranPalActionButton(
              label: 'Send SOS',
              style: ActionButtonStyle.emergency,
              size: ActionButtonSize.large,
              onPressed: _busy ? null : () => unawaited(_confirmAndSendSos()),
            ),
            GranPalActionButton(
              label: 'Cancel',
              style: ActionButtonStyle.tertiary,
              size: ActionButtonSize.large,
              onPressed: _cancelScreen,
            ),
          ],
        ),
      ),
    );
  }
}

class _TypePhraseDialog extends StatefulWidget {
  const _TypePhraseDialog();

  @override
  State<_TypePhraseDialog> createState() => _TypePhraseDialogState();
}

class _TypePhraseDialogState extends State<_TypePhraseDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _errorText = 'Write a phrase first.');
      return;
    }
    Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      elevation: 0,
      backgroundColor: Colors.transparent,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: GranPalColors.bgSurface,
          borderRadius: BorderRadius.circular(GranPalRadii.radius20),
          boxShadow: GranPalShadows.elevation2,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(GranPalSpacing.space24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: const Text(
                  'Type a voice command',
                  style: GranPalTextStyles.title,
                ),
              ),
              const SizedBox(height: GranPalSpacing.space8),
              Text(
                'Write what you would say, and GranPal will do it.',
                style: GranPalTextStyles.bodyDefault.copyWith(
                  color: GranPalColors.textSecondary,
                ),
              ),
              const SizedBox(height: GranPalSpacing.space16),
              GranPalTextField(
                label: 'Phrase',
                hint: 'e.g. Call my daughter',
                controller: _controller,
                autofocus: true,
                errorText: _errorText,
                textInputAction: TextInputAction.send,
                onChanged: (_) {
                  if (_errorText != null) setState(() => _errorText = null);
                },
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: GranPalSpacing.space16),
              GranPalActionButton(
                label: 'Send',
                size: ActionButtonSize.large,
                onPressed: _submit,
              ),
              const SizedBox(height: GranPalSpacing.space8),
              GranPalActionButton(
                label: 'Cancel',
                style: ActionButtonStyle.secondary,
                size: ActionButtonSize.large,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
