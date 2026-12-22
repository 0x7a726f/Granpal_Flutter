import 'package:material_ui/material_ui.dart';

import '../../data/models/voice_demo_data.dart';
import '../../theme/theme.dart';
import '../atoms/granpal_suggestion_chip.dart';

/// Voice Hints (Figma molecule 94:544): warm container with an overline and
/// three example voice commands shown as tappable [GranPalSuggestionChip]s.
class GranPalVoiceHints extends StatelessWidget {
  const GranPalVoiceHints({
    super.key,
    required this.options,
    this.onOptionSelected,
    this.heading = 'YOU CAN SAY',
  });

  final List<VoicePromptOption> options;
  final ValueChanged<VoicePromptOption>? onOptionSelected;
  final String heading;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(GranPalSpacing.space16),
      decoration: const BoxDecoration(
        color: GranPalColors.bgWarm,
        borderRadius: BorderRadius.all(Radius.circular(GranPalRadii.radius16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            heading,
            style: GranPalTextStyles.overline.copyWith(
              color: GranPalColors.textSecondary,
            ),
          ),
          for (final option in options) ...[
            const SizedBox(height: GranPalSpacing.space8),
            GranPalSuggestionChip(
              label: '“${option.phrase}”',
              onTap: onOptionSelected == null
                  ? null
                  : () => onOptionSelected!(option),
            ),
          ],
        ],
      ),
    );
  }
}
