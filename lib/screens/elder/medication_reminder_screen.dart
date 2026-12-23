import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/models/medication.dart';
import '../../services/route_observer.dart';
import '../../services/speech_recognition.dart';
import '../../services/text_to_speech.dart';
import '../../services/vibration.dart';
import '../../services/voice_intent_classifier.dart';
import '../../widgets/molecules/granpal_listening_bar.dart';
import '../../widgets/organisms/elder_medication_reminder.dart';
import '../../widgets/organisms/granpal_action_dialog.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';

/// E4 medication reminder (Figma 182:6726).
class MedicationReminderScreen extends StatefulWidget {
  const MedicationReminderScreen({
    super.key,
    required this.medication,
    required this.onConfirm,
    required this.onLater,
    this.isDue = true,
    this.voicePromptsEnabled = true,
    this.vibrationEnabled = true,
  });

  /// Spoken reminder read aloud when C8 **Voice prompts** is enabled.
  static String spokenPrompt(Medication medication, {required bool isDue}) =>
      isDue
      ? 'It’s time for your medication. ${medication.name}, '
            '${medication.dosage}. Say I’ve taken it or Later.'
      : 'Your next medication is ${medication.name}, '
            '${medication.dosage}, at ${spokenTime(medication.scheduledHour, medication.scheduledMinute)}.';

  final Medication medication;

  /// False when Grandpa opens a dose before its time (early confirmation).
  final bool isDue;

  /// Mirrors Grandpa's C8 **Voice prompts** preference.
  final bool voicePromptsEnabled;

  /// Mirrors Grandpa's C8 **Vibration** preference.
  final bool vibrationEnabled;
  final Future<void> Function() onConfirm;
  final Future<void> Function() onLater;

  @override
  State<MedicationReminderScreen> createState() =>
      _MedicationReminderScreenState();
}

class _MedicationReminderScreenState extends State<MedicationReminderScreen>
    with RouteAware {
  static const int _maxSilentRetries = 2;

  bool _isSaving = false;
  bool _voiceDialogOpen = false;
  bool _coveredByPage = false;
  bool _subscribedToObserver = false;
  bool _fatalSpeechError = false;
  int _silentRetries = 0;
  String? _errorText;
  ListeningBarState _listeningState = ListeningBarState.listening;
  Timer? _relistenTimer;
  late final AppLifecycleListener _lifecycle;
  bool _appPaused = false;

  bool get _canListen =>
      mounted &&
      !_appPaused &&
      !_isSaving &&
      !_voiceDialogOpen &&
      !_coveredByPage &&
      !_fatalSpeechError &&
      ModalRoute.of(context)?.isCurrent == true;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onPause: _onAppPaused,
      onResume: _onAppResumed,
    );
    unawaited(_checkMicrophone());
    if (widget.voicePromptsEnabled) {
      unawaited(_speakThenListen());
    } else {
      unawaited(_startSpeechListening());
    }
    if (widget.vibrationEnabled) {
      unawaited(
        GranPalVibration.vibrate(
          VibrationPattern.medicationReminder,
          owner: this,
        ),
      );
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
    _coveredByPage = true;
    _relistenTimer?.cancel();
    unawaited(SpeechRecognition.cancel(owner: this));
    unawaited(TextToSpeech.stop(owner: this));
  }

  @override
  void didPopNext() {
    _coveredByPage = false;
    if (mounted && !_isSaving && !_voiceDialogOpen && !_fatalSpeechError) {
      _silentRetries = 0;
      unawaited(_startSpeechListening());
    }
  }

  /// Another app is in front: the microphone must not stay on. The spoken
  /// reminder stops too, so GranPal does not hear itself after returning.
  void _onAppPaused() {
    _appPaused = true;
    _relistenTimer?.cancel();
    unawaited(SpeechRecognition.cancel(owner: this));
    unawaited(TextToSpeech.stop(owner: this));
  }

  void _onAppResumed() {
    if (!_appPaused) return;
    _appPaused = false;
    if (_canListen) {
      _silentRetries = 0;
      unawaited(_startSpeechListening());
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    if (_subscribedToObserver) {
      granPalRouteObserver.unsubscribe(this);
    }
    _relistenTimer?.cancel();
    unawaited(SpeechRecognition.cancel(owner: this));
    unawaited(TextToSpeech.stop(owner: this));
    unawaited(GranPalVibration.cancel(owner: this));
    super.dispose();
  }

  /// Without the microphone permission the bar never says "Listening…", not
  /// even while the reminder is still being spoken.
  Future<void> _checkMicrophone() async {
    if (await SpeechRecognition.hasPermission() || !mounted) return;
    setState(() => _listeningState = ListeningBarState.unavailable);
  }

  Future<void> _speakThenListen() async {
    final spoken = await TextToSpeech.speak(
      MedicationReminderScreen.spokenPrompt(
        widget.medication,
        isDue: widget.isDue,
      ),
      owner: this,
      onComplete: () {
        if (_canListen) unawaited(_startSpeechListening());
      },
    );
    if (!spoken &&
        mounted &&
        !_isSaving &&
        !_voiceDialogOpen &&
        !_coveredByPage &&
        !_fatalSpeechError) {
      await _startSpeechListening();
    }
  }

  Future<void> _startSpeechListening({bool keepNotUnderstood = false}) async {
    _relistenTimer?.cancel();
    if (!mounted ||
        _appPaused ||
        _isSaving ||
        _voiceDialogOpen ||
        _coveredByPage ||
        _fatalSpeechError) {
      return;
    }
    if (!keepNotUnderstood &&
        _listeningState == ListeningBarState.notUnderstood) {
      setState(() => _listeningState = ListeningBarState.listening);
    }
    final started = await SpeechRecognition.startListening(
      owner: this,
      onResult: _onSpeechResult,
      onNoMatch: _onSpeechNotUnderstood,
      onError: _onSpeechError,
    );
    if (!mounted ||
        _appPaused ||
        _isSaving ||
        _voiceDialogOpen ||
        _coveredByPage) {
      if (started) unawaited(SpeechRecognition.cancel(owner: this));
    } else if (!started) {
      setState(() => _listeningState = ListeningBarState.unavailable);
    } else if (!_fatalSpeechError &&
        _listeningState == ListeningBarState.unavailable) {
      setState(() => _listeningState = ListeningBarState.listening);
    }
  }

  void _onSpeechResult(String words, {required bool isFinal}) {
    if (!_canListen) return;
    final trimmed = words.trim();
    if (trimmed.isEmpty) return;
    _silentRetries = 0;
    if (!isFinal) {
      if (_listeningState != ListeningBarState.listening) {
        setState(() => _listeningState = ListeningBarState.listening);
      }
      return;
    }
    final prediction = VoiceIntentClassifier.classifyMedicationReply(trimmed);
    switch (prediction.intent) {
      case MedicationVoiceIntent.confirmTaken
          when VoiceIntentClassifier.isClearTaken(trimmed):
        unawaited(_save(widget.onConfirm));
      case MedicationVoiceIntent.snoozeLater:
        unawaited(_save(widget.onLater));
      case MedicationVoiceIntent.confirmTaken:
      case MedicationVoiceIntent.unknown:
        _onSpeechNotUnderstood();
    }
  }

  void _onSpeechNotUnderstood() {
    if (!mounted || _isSaving || _voiceDialogOpen || _coveredByPage) return;
    _silentRetries++;
    setState(() => _listeningState = ListeningBarState.notUnderstood);
    _relistenTimer?.cancel();
    if (_silentRetries > _maxSilentRetries) return;
    _relistenTimer = Timer(const Duration(milliseconds: 1200), () {
      if (_canListen) {
        unawaited(_startSpeechListening(keepNotUnderstood: true));
      }
    });
  }

  void _onSpeechError(String error) {
    if (error != SpeechRecognition.permissionError) {
      _onSpeechNotUnderstood();
      return;
    }
    if (!mounted || _isSaving || _voiceDialogOpen || _coveredByPage) return;
    _fatalSpeechError = true;
    _relistenTimer?.cancel();
    setState(() => _listeningState = ListeningBarState.unavailable);
  }

  Future<void> _openVoiceReply() async {
    if (_isSaving || _voiceDialogOpen || _coveredByPage) return;
    _voiceDialogOpen = true;
    _relistenTimer?.cancel();
    unawaited(SpeechRecognition.cancel(owner: this));
    unawaited(TextToSpeech.stop(owner: this));
    final response = await showDialog<bool>(
      context: context,
      builder: (_) => const GranPalVoiceReplyDialog(
        choices: [
          (label: 'I’ve taken it', value: true),
          (label: 'Later', value: false),
        ],
      ),
    );
    _voiceDialogOpen = false;
    if (!mounted) return;
    if (response != null) {
      await _save(response ? widget.onConfirm : widget.onLater);
    } else if (_canListen) {
      _silentRetries = 0;
      unawaited(_startSpeechListening());
    }
  }

  Future<void> _save(Future<void> Function() action) async {
    if (_isSaving || ModalRoute.isCurrentOf(context) != true) return;
    _relistenTimer?.cancel();
    unawaited(SpeechRecognition.cancel(owner: this));
    unawaited(TextToSpeech.stop(owner: this));
    unawaited(GranPalVibration.cancel(owner: this));
    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    try {
      await action();
    } on Exception {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorText = 'Could not save your response. Try again.';
      });
      if (_canListen) {
        _silentRetries = 0;
        unawaited(_startSpeechListening());
      }
      return;
    }

    if (mounted && ModalRoute.isCurrentOf(context) == true) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isSaving,
      child: Scaffold(
        // Figma E4 has no Back arrow; Android Back still closes it.
        appBar: const GranPalTopAppBar(title: 'Medication reminder'),
        body: SafeArea(
          top: false,
          child: ElderMedicationReminder(
            medication: widget.medication,
            isDue: widget.isDue,
            listeningState: _listeningState,
            onConfirm: _isSaving ? null : () => _save(widget.onConfirm),
            onLater: _isSaving ? null : () => _save(widget.onLater),
            onVoiceReply: _isSaving ? null : _openVoiceReply,
            errorText: _errorText,
          ),
        ),
      ),
    );
  }
}
