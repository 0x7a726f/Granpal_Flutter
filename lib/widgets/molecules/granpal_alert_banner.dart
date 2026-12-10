import 'package:material_ui/material_ui.dart';

import '../../data/models/alert_event.dart';
import '../../theme/theme.dart';

/// Alert Banner (Figma 93:550) at the top of C5 Emergency alert.
///
/// Danger background with a 2 dp red border. The header shows the type
/// label and the time; below come the title and the fixed explanation.
/// Each Figma variant has its own icon:
/// * No response (fall check timed out): clock.
/// * SOS (held 2 s): warning triangle.
/// * Help requested (answered "I need help"): alert circle.
class GranPalAlertBanner extends StatelessWidget {
  const GranPalAlertBanner({
    super.key,
    required this.icon,
    required this.typeLabel,
    required this.time,
    required this.title,
    required this.detail,
  });

  /// Banner for a saved alert, with the icon of its Figma variant.
  factory GranPalAlertBanner.forAlert(AlertEvent alert) => GranPalAlertBanner(
    icon: iconFor(alert.type),
    typeLabel: alert.type.bannerLabel,
    time: alert.formattedTime,
    title: alert.title,
    detail: alert.detailText ?? alert.subtitle,
  );

  final IconData icon;
  final String typeLabel;
  final String time;
  final String title;
  final String detail;

  static IconData iconFor(AlertType type) => switch (type) {
    AlertType.possibleFallNoResponse => Icons.schedule,
    AlertType.helpRequested => Icons.error_outline,
    _ => Icons.warning_amber,
  };

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(GranPalSpacing.space16),
    decoration: BoxDecoration(
      color: GranPalColors.statusDangerBg,
      borderRadius: BorderRadius.circular(GranPalRadii.radius16),
      border: Border.all(
        color: GranPalColors.statusDanger,
        width: GranPalStrokes.stroke2,
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              icon,
              size: GranPalSizes.icon,
              color: GranPalColors.statusDanger,
            ),
            const SizedBox(width: GranPalSpacing.space8),
            Expanded(
              child: Text(
                typeLabel,
                style: GranPalTextStyles.overline.copyWith(
                  color: GranPalColors.statusDanger,
                ),
              ),
            ),
            const SizedBox(width: GranPalSpacing.space8),
            Text(
              time,
              style: GranPalTextStyles.labelSmall.copyWith(
                color: GranPalColors.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: GranPalSpacing.space8),
        Text(
          title,
          style: GranPalTextStyles.title.copyWith(
            color: GranPalColors.textPrimary,
          ),
        ),
        const SizedBox(height: GranPalSpacing.space8),
        Text(
          detail,
          style: GranPalTextStyles.bodyDefault.copyWith(
            color: GranPalColors.textSecondary,
          ),
        ),
      ],
    ),
  );
}
