import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/seed/granpal_seed_data.dart';
import '../../services/text_to_speech.dart';
import '../../services/vibration.dart';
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
  static String spokenPrompt(String? alertRecipients) => alertRecipients == null
      ? 'Possible fall detected. Are you okay? Say I’m OK or Help.'
      : 'Possible fall detected. Are you okay? Say I’m OK or Help. '
            'If you do not answer, we will alert $alertRecipients.';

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

  late final Timer _countdown;
  late final int _totalSeconds;
  late int _secondsRemaining;
  DialogRoute<FallResponse>? _voiceReply;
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

    if (widget.playInitialAlerts) {
      if (widget.voicePromptsEnabled) {
        unawaited(
          TextToSpeech.speak(
            FallCheckScreen.spokenPrompt(widget.alertRecipients),
            owner: this,
          ),
        );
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
    } else if (_secondsRemaining <= GranPalCountdown.urgentFrom &&
        widget.vibrationEnabled) {
      unawaited(
        GranPalVibration.vibrate(VibrationPattern.fallCheckUrgent, owner: this),
      );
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
    unawaited(TextToSpeech.stop(owner: this));
    unawaited(GranPalVibration.cancel(owner: this));
    super.dispose();
  }

  void _finish(FallResponse response) {
    if (_finished) return;
    _finished = true;
    _countdown.cancel();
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
    unawaited(TextToSpeech.stop(owner: this));
    final route = DialogRoute<FallResponse>(
      context: context,
      barrierColor: DialogTheme.of(context).barrierColor,
      builder: (_) => const GranPalVoiceReplyDialog(choices: _voiceChoices),
    );
    _voiceReply = route;
    final response = await Navigator.of(context).push(route);
    _voiceReply = null;
    if (mounted && response != null) _finish(response);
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
