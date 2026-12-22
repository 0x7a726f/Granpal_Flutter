import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';

/// States of the E3 Voice Indicator (Figma 49:863). Unavailable is ours, for
/// when GranPal is not listening: no microphone, or after a family call.
enum VoiceIndicatorState { listening, processing, notUnderstood, unavailable }

/// Voice Indicator (Figma molecule 49:863): non-interactive 170 dp circular
/// status indicator showing a 56 dp mic icon and a Caption status label.
class GranPalVoiceIndicator extends StatelessWidget {
  const GranPalVoiceIndicator({super.key, required this.state});

  final VoiceIndicatorState state;

  static const double diameter = 170;
  static const double iconSize = 56;

  String get statusLabel => switch (state) {
    VoiceIndicatorState.listening => 'Listening…',
    VoiceIndicatorState.processing => 'Processing…',
    VoiceIndicatorState.notUnderstood => 'Please repeat',
    VoiceIndicatorState.unavailable => 'Tap or type a phrase',
  };

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      label: statusLabel,
      child: ExcludeSemantics(
        child: Container(
          width: diameter,
          height: diameter,
          padding: const EdgeInsets.symmetric(
            horizontal: GranPalSpacing.space12,
          ),
          decoration: const BoxDecoration(
            color: GranPalColors.stateSelected,
            shape: BoxShape.circle,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.mic_none,
                size: iconSize,
                color: GranPalColors.actionPrimary,
              ),
              const SizedBox(height: GranPalSpacing.space8),
              Text(
                statusLabel,
                textAlign: TextAlign.center,
                style: GranPalTextStyles.caption.copyWith(
                  color: GranPalColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
