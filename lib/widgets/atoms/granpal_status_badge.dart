import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';

/// Figma Status Badge tones: Neutral (Pending, Delivered), Success
/// (Confirmed, Seen, Connected), Warning (Waiting), Danger (Missed).
enum StatusBadgeTone {
  neutral(GranPalColors.statusNeutralBg, GranPalColors.textSecondary),
  success(GranPalColors.statusOkBg, GranPalColors.statusOk),
  warning(GranPalColors.statusWarningBg, GranPalColors.statusWarning),
  danger(GranPalColors.statusDangerBg, GranPalColors.statusDanger);

  const StatusBadgeTone(this.background, this.foreground);

  final Color background;
  final Color foreground;
}

/// GranPal Status Badge (Figma atom 92:429): a short status in a pill.
class GranPalStatusBadge extends StatelessWidget {
  const GranPalStatusBadge({
    super.key,
    required this.label,
    this.tone = StatusBadgeTone.neutral,
  });

  final String label;
  final StatusBadgeTone tone;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(GranPalRadii.full),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: GranPalSpacing.space12,
          vertical: GranPalSpacing.space4,
        ),
        child: Text(
          label,
          style: GranPalTextStyles.labelSmall.copyWith(color: tone.foreground),
        ),
      ),
    );
  }
}
