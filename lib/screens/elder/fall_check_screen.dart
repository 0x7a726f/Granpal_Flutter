import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/seed/granpal_seed_data.dart';
import '../../services/speech_recognition.dart';
import '../../services/text_to_speech.dart';
import '../../services/vibration.dart';
import '../../services/voice_intent_classifier.dart';
import '../../theme/theme.dart';
import '../../widgets/atoms/granpal_action_button.dart';
import '../../widgets/atoms/granpal_status_icon.dart';
import '../../widgets/molecules/granpal_countdown.dart';
import '../../widgets/molecules/granpal_listening_bar.dart';
import '../../widgets/organisms/granpal_action_dialog.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';
import '../../widgets/templates/granpal_actions_layout.dart';

enum FallResponse { okay, help, timedOut }

/// E2 (Figma 182:6700) enters from the demo trigger and will also serve the
/// sensor trigger. With no answer in 20 seconds the caregivers are alerted.
class FallCheckScreen extends StatefulWidget {
  const FallCheckScreen({
    super.key,
    this.alertRecipients,
    this.voicePromptsEnabled = true,
    this.vibrationEnabled = true,
    this.initialSecondsRemaining,
    this.playInitialAlerts = true,
  });

  /// Spoken safety check prompt used when C8 **Voice prompts** is enabled.
  /// Kept to about 4 seconds, because GranPal listens only after it ends; who
  /// is alerted is written on the screen.
  static const String spokenPrompt =
      'Possible fall. Are you okay? Say I’m OK, or Help.';

  /// Who is alerted when time runs out, e.g. "Maria and Nikos".
  final String? alertRecipients;

  /// Mirrors Grandpa's C8 **Voice prompts** preference.
  final bool voicePromptsEnabled;

  /// Mirrors Grandpa's C8 **Vibration** preference.
  final bool vibrationEnabled;

  /// Remaining seconds when handing off an active background fall check.
  final int? initialSecondsRemaining;

  /// Whether to speak and play the opening vibration pulse on mount. Set to
  /// `false` when handing off from a background check that already alerted.
  final bool playInitialAlerts;

  @override
  State<FallCheckScreen> createState() => _FallCheckScreenState();
}

class _FallCheckScreenState extends State<FallCheckScreen> {
  static const _voiceChoices = [
    (label: 'I’m OK', value: FallResponse.okay),
    (label: 'Help', value: FallResponse.help),
  ];

  static const int _maxSilentRetries = 2;

  late final Timer _countdown;
  late final int _totalSeconds;
  late int _secondsRemaining;
  DialogRoute<FallResponse>? _voiceReply;
  ListeningBarState _listeningState = ListeningBarState.listening;
  Timer? _relistenTimer;
  int _silentRetries = 0;
  bool _fatalSpeechError = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    final maxSeconds = GranPalDemoConstants.fallCheckCountdown.inSeconds;
    _totalSeconds = (widget.initialSecondsRemaining ?? maxSeconds).clamp(
      1,
      maxSeconds,
    );
    _secondsRemaining = _totalSeconds;

    unawaited(_checkMicrophone());
    if (widget.playInitialAlerts) {
      if (widget.voicePromptsEnabled) {
        unawaited(_speakThenListen());
      } else {
        unawaited(_startSpeechListening());
      }
      if (widget.vibrationEnabled) {
        unawaited(
          GranPalVibration.vibrate(
            _secondsRemaining <= GranPalCountdown.urgentFrom
                ? VibrationPattern.fallCheckUrgent
                : VibrationPattern.fallCheck,
            owner: this,
          ),
        );
      }
    } else {
      unawaited(_startSpeechListening());
      if (_secondsRemaining <= GranPalCountdown.urgentFrom &&
          widget.vibrationEnabled) {
        unawaited(
          GranPalVibration.vibrate(
            VibrationPattern.fallCheckUrgent,
            owner: this,
          ),
        );
      }
    }

    _countdown = Timer.periodic(const Duration(seconds: 1), (timer) {
      final remaining = _totalSeconds - timer.tick;
      if (remaining <= 0) {
        _finish(FallResponse.timedOut);
      } else {
        setState(() => _secondsRemaining = remaining);
        if (remaining == GranPalCountdown.urgentFrom &&
            widget.vibrationEnabled) {
          unawaited(
            GranPalVibration.vibrate(
              VibrationPattern.fallCheckUrgent,
              owner: this,
            ),
          );
        }
      }
    });
  }

  @override
  void dispose() {
    _countdown.cancel();
    _relistenTimer?.cancel();
    unawaited(SpeechRecognition.cancel(owner: this));
    unawaited(TextToSpeech.stop(owner: this));
    unawaited(GranPalVibration.cancel(owner: this));
    super.dispose();
  }

  /// Without the microphone permission the bar never says "Listening…", not
  /// even while the question is still being spoken.
  Future<void> _checkMicrophone() async {
    if (await SpeechRecognition.hasPermission() || !mounted) return;
    setState(() => _listeningState = ListeningBarState.unavailable);
  }

  Future<void> _speakThenListen() async {
    final spoken = await TextToSpeech.speak(
      FallCheckScreen.spokenPrompt,
      owner: this,
      onComplete: () {
        if (mounted && !_finished) unawaited(_startSpeechListening());
      },
    );
    if (!spoken && mounted && !_finished) {
      await _startSpeechListening();
    }
  }

  Future<void> _startSpeechListening({bool keepNotUnderstood = false}) async {
    _relistenTimer?.cancel();
    if (!mounted || _finished || _voiceReply != null || _fatalSpeechError) {
      return;
    }
    if (!keepNotUnderstood &&
        _listeningState == ListeningBarState.notUnderstood) {
      setState(() => _listeningState = ListeningBarState.listening);
    }
    final started = await SpeechRecognition.startListening(
      owner: this,
      listenFor: Duration(seconds: _secondsRemaining),
      pauseFor: const Duration(seconds: 2),
      onResult: _onSpeechResult,
      onNoMatch: _onSpeechNotUnderstood,
      onError: _onSpeechError,
    );
    if (!mounted || _finished || _voiceReply != null) return;
    if (!started) {
      setState(() => _listeningState = ListeningBarState.unavailable);
    } else if (!_fatalSpeechError &&
        _listeningState == ListeningBarState.unavailable) {
      setState(() => _listeningState = ListeningBarState.listening);
    }
  }

  void _onSpeechResult(String words, {required bool isFinal}) {
    if (!mounted ||
        _finished ||
        _voiceReply != null ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final trimmed = words.trim();
    if (trimmed.isEmpty) return;
    _silentRetries = 0;
    if (!isFinal) {
      if (_listeningState != ListeningBarState.listening) {
        setState(() => _listeningState = ListeningBarState.listening);
      }
      return;
    }
    final prediction = VoiceIntentClassifier.classify(trimmed);
    switch (prediction.intent) {
      case VoiceIntent.confirmOk when VoiceIntentClassifier.isClearOk(trimmed):
        _finish(FallResponse.okay);
      case VoiceIntent.sendSos:
      // After a fall, "call my daughter" is a request for help.
      case VoiceIntent.callFamily:
        _finish(FallResponse.help);
      case VoiceIntent.confirmOk:
      case VoiceIntent.unknown:
        _onSpeechNotUnderstood();
    }
  }

  void _onSpeechNotUnderstood() {
    if (!mounted || _finished || _voiceReply != null) return;
    _silentRetries++;
    setState(() => _listeningState = ListeningBarState.notUnderstood);
    _relistenTimer?.cancel();
    if (_silentRetries > _maxSilentRetries || _secondsRemaining <= 2) return;
    _relistenTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted &&
          !_finished &&
          _voiceReply == null &&
          !_fatalSpeechError &&
          ModalRoute.of(context)?.isCurrent == true) {
        unawaited(_startSpeechListening(keepNotUnderstood: true));
      }
    });
  }

  void _onSpeechError(String error) {
    if (error != SpeechRecognition.permissionError) {
      _onSpeechNotUnderstood();
      return;
    }
    if (!mounted || _finished || _voiceReply != null) return;
    _fatalSpeechError = true;
    _relistenTimer?.cancel();
    setState(() => _listeningState = ListeningBarState.unavailable);
  }

  void _finish(FallResponse response) {
    if (_finished) return;
    _finished = true;
    _countdown.cancel();
    _relistenTimer?.cancel();
    unawaited(SpeechRecognition.cancel(owner: this));
    unawaited(TextToSpeech.stop(owner: this));
    unawaited(GranPalVibration.cancel(owner: this));
    final navigator = Navigator.of(context);
    final voiceReply = _voiceReply;
    if (voiceReply != null && voiceReply.isActive) {
      navigator.removeRoute(voiceReply);
    }
    navigator.pop(response);
  }

  Future<void> _openVoiceReply() async {
    if (_finished || _voiceReply != null) return;
    _relistenTimer?.cancel();
    unawaited(SpeechRecognition.cancel(owner: this));
    unawaited(TextToSpeech.stop(owner: this));
    final route = DialogRoute<FallResponse>(
      context: context,
      barrierColor: DialogTheme.of(context).barrierColor,
      builder: (_) => const GranPalVoiceReplyDialog(choices: _voiceChoices),
    );
    _voiceReply = route;
    final response = await Navigator.of(context).push(route);
    _voiceReply = null;
    if (!mounted) return;
    if (response != null) {
      _finish(response);
    } else if (!_finished && !_fatalSpeechError) {
      _silentRetries = 0;
      unawaited(_startSpeechListening());
    }
  }

  @override
  Widget build(BuildContext context) {
    final recipients = widget.alertRecipients;
    final mutedLarge = GranPalTextStyles.bodyLarge.copyWith(
      color: GranPalColors.textSecondary,
    );
    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: const GranPalTopAppBar(title: 'Safety check'),
        body: SafeArea(
          top: false,
          child: GranPalActionsLayout(
            centerContent: true,
            content: [
              Text(
                'Possible fall detected',
                textAlign: TextAlign.center,
                style: mutedLarge,
              ),
              const SizedBox(height: GranPalSpacing.space16),
              const Center(
                child: GranPalStatusIcon(type: StatusIconType.warning),
              ),
              const SizedBox(height: GranPalSpacing.space16),
              Semantics(
                header: true,
                child: const Text(
                  'Are you okay?',
                  textAlign: TextAlign.center,
                  style: GranPalTextStyles.headline,
                ),
              ),
              const SizedBox(height: GranPalSpacing.space24),
              GranPalListeningBar(
                hint: 'Say “I’m OK” or “Help”',
                state: _listeningState,
                onTap: _openVoiceReply,
              ),
              const SizedBox(height: GranPalSpacing.space24),
              Center(child: GranPalCountdown(secondsLeft: _secondsRemaining)),
              const SizedBox(height: GranPalSpacing.space8),
              Text(
                recipients == null
                    ? 'If you do not answer, GranPal will save an alert.'
                    : 'If you do not answer, we will alert $recipients.',
                textAlign: TextAlign.center,
                style: mutedLarge,
              ),
            ],
            actions: [
              GranPalActionButton(
                label: 'I need help',
                style: ActionButtonStyle.emergency,
                size: ActionButtonSize.large,
                onPressed: () => _finish(FallResponse.help),
              ),
              GranPalActionButton(
                label: 'I’m OK',
                style: ActionButtonStyle.secondary,
                size: ActionButtonSize.large,
                onPressed: () => _finish(FallResponse.okay),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
