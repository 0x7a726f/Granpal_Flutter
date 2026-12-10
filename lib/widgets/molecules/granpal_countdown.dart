import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';

/// GranPal Countdown (Figma molecule 93:492): clock icon and the time left
/// to answer the fall check. It turns Urgent (red) for the last 5 seconds.
class GranPalCountdown extends StatelessWidget {
  const GranPalCountdown({super.key, required this.secondsLeft});

  final int secondsLeft;

  /// Seconds left at which the Running state switches to Urgent.
  static const int urgentFrom = 5;

  bool get isUrgent => secondsLeft <= urgentFrom;

  @override
  Widget build(BuildContext context) {
    final foreground = isUrgent
        ? GranPalColors.statusDanger
        : GranPalColors.textPrimary;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: isUrgent
            ? GranPalColors.statusDangerBg
            : GranPalColors.statusNeutralBg,
        borderRadius: BorderRadius.circular(GranPalRadii.full),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: GranPalSpacing.space16,
          vertical: GranPalSpacing.space8,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.schedule,
              size: GranPalSizes.icon,
              color: isUrgent
                  ? GranPalColors.statusDanger
                  : GranPalColors.textPrimary,
            ),
            const SizedBox(width: GranPalSpacing.space8),
            Flexible(
              child: Text(
                secondsLeft == 1
                    ? '1 second left'
                    : '$secondsLeft seconds left',
                style: GranPalTextStyles.labelDefault.copyWith(
                  color: foreground,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
