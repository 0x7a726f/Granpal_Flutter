import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/seed/granpal_seed_data.dart';
import '../../theme/theme.dart';
import '../../widgets/atoms/granpal_action_button.dart';
import '../../widgets/organisms/granpal_action_dialog.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';

enum FallResponse { okay, help, timedOut }

/// E2 enters from the demo trigger and will also serve the sensor trigger.
class FallCheckScreen extends StatefulWidget {
  const FallCheckScreen({super.key});

  @override
  State<FallCheckScreen> createState() => _FallCheckScreenState();
}

class _FallCheckScreenState extends State<FallCheckScreen> {
  static const _choices = [
    (label: "I'm OK", value: FallResponse.okay),
    (label: 'I need help', value: FallResponse.help),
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
      builder: (_) => const GranPalVoiceReplyDialog(choices: _choices),
    );
    _voiceReply = route;
    final response = await Navigator.of(context).push(route);
    _voiceReply = null;
    if (mounted && response != null) _finish(response);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: const GranPalTopAppBar(title: 'Safety check'),
        body: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
            children: [
              const Text('Are you okay?', style: GranPalTextStyles.headline),
              const SizedBox(height: GranPalSpacing.space12),
              const Text(
                'GranPal detected a possible fall.',
                style: GranPalTextStyles.bodyLarge,
              ),
              const SizedBox(height: GranPalSpacing.space16),
              Text(
                '$_secondsRemaining seconds remaining',
                style: GranPalTextStyles.title,
              ),
              const SizedBox(height: GranPalSpacing.space8),
              const Text(
                'A demo alert will be recorded if time runs out.',
                style: GranPalTextStyles.bodyLarge,
              ),
              const SizedBox(height: GranPalSpacing.space24),
              for (final (index, choice) in _choices.indexed) ...[
                if (index > 0) const SizedBox(height: GranPalSpacing.space8),
                GranPalActionButton(
                  label: choice.label,
                  size: ActionButtonSize.large,
                  style: index == 0
                      ? ActionButtonStyle.primary
                      : ActionButtonStyle.secondary,
                  onPressed: () => _finish(choice.value),
                ),
              ],
              const SizedBox(height: GranPalSpacing.space12),
              GranPalActionButton(
                label: 'Voice reply',
                icon: Icons.mic_none,
                style: ActionButtonStyle.tertiary,
                size: ActionButtonSize.large,
                onPressed: _openVoiceReply,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
