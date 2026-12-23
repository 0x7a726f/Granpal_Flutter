import 'dart:math' as math;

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
    // The touch area is higher than the pill, so the gaps get smaller by the
    // same amount and the pills stay 8 dp apart, as in Figma.
    final extra =
        GranPalTapTarget.minOf(context) - GranPalSuggestionChip.minHeight;
    final edge = math.max(0.0, GranPalSpacing.space8 - extra / 2);
    final gap = math.max(0.0, GranPalSpacing.space8 - extra);
    return Container(
      padding: const EdgeInsets.all(GranPalSpacing.space16)
          .copyWith(bottom: GranPalSpacing.space8 + edge),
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
          for (final (index, option) in options.indexed) ...[
            SizedBox(height: index == 0 ? edge : gap),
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
