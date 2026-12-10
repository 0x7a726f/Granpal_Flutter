import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/seed/granpal_seed_data.dart';
import '../../theme/theme.dart';
import '../../widgets/atoms/granpal_action_button.dart';
import '../../widgets/atoms/granpal_status_icon.dart';
import '../../widgets/molecules/granpal_countdown.dart';
import '../../widgets/molecules/granpal_listening_bar.dart';
import '../../widgets/organisms/granpal_action_dialog.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';

enum FallResponse { okay, help, timedOut }

/// E2 (Figma 182:6700) enters from the demo trigger and will also serve the
/// sensor trigger. With no answer in 20 seconds the caregivers are alerted.
class FallCheckScreen extends StatefulWidget {
  const FallCheckScreen({super.key, this.alertRecipients});

  /// Who is alerted when time runs out, e.g. "Maria and Nikos".
  final String? alertRecipients;

  @override
  State<FallCheckScreen> createState() => _FallCheckScreenState();
}

class _FallCheckScreenState extends State<FallCheckScreen> {
  static const _voiceChoices = [
    (label: "I'm OK", value: FallResponse.okay),
    (label: 'Help', value: FallResponse.help),
  ];

  late final Timer _countdown;
  int _secondsRemaining = GranPalDemoConstants.fallCheckCountdown.inSeconds;
  DialogRoute<FallResponse>? _voiceReply;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _countdown = Timer.periodic(const Duration(seconds: 1), (timer) {
      final remaining =
          GranPalDemoConstants.fallCheckCountdown.inSeconds - timer.tick;
      if (remaining <= 0) {
        _finish(FallResponse.timedOut);
      } else {
        setState(() => _secondsRemaining = remaining);
      }
    });
  }

  @override
  void dispose() {
    _countdown.cancel();
    super.dispose();
  }

  void _finish(FallResponse response) {
    if (_finished) return;
    _finished = true;
    _countdown.cancel();
    final navigator = Navigator.of(context);
    final voiceReply = _voiceReply;
    if (voiceReply != null && voiceReply.isActive) {
      navigator.removeRoute(voiceReply);
    }
    navigator.pop(response);
  }

  Future<void> _openVoiceReply() async {
    if (_finished || _voiceReply != null) return;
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
          child: Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      GranPalSpacing.screenMargin,
                      GranPalSpacing.space24,
                      GranPalSpacing.screenMargin,
                      0,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight:
                            (constraints.maxHeight - GranPalSpacing.space24)
                                .clamp(0, double.infinity),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Possible fall detected',
                            textAlign: TextAlign.center,
                            style: mutedLarge,
                          ),
                          const SizedBox(height: GranPalSpacing.space16),
                          const GranPalStatusIcon(type: StatusIconType.warning),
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
                          GranPalCountdown(secondsLeft: _secondsRemaining),
                          const SizedBox(height: GranPalSpacing.space8),
                          Text(
                            recipients == null
                                ? 'If you do not answer, GranPal will save '
                                      'an alert.'
                                : 'If you do not answer, we will alert '
                                      '$recipients.',
                            textAlign: TextAlign.center,
                            style: mutedLarge,
                          ),
                          const SizedBox(height: GranPalSpacing.space16),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  GranPalSpacing.screenMargin,
                  GranPalSpacing.space16,
                  GranPalSpacing.screenMargin,
                  GranPalSpacing.space24,
                ),
                child: Column(
                  children: [
                    GranPalActionButton(
                      label: 'I need help',
                      style: ActionButtonStyle.emergency,
                      size: ActionButtonSize.large,
                      onPressed: () => _finish(FallResponse.help),
                    ),
                    const SizedBox(height: GranPalSpacing.space12),
                    GranPalActionButton(
                      label: "I'm OK",
                      style: ActionButtonStyle.secondary,
                      size: ActionButtonSize.large,
                      onPressed: () => _finish(FallResponse.okay),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
