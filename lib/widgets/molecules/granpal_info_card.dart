import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';

enum InfoCardTone {
  neutral(GranPalColors.bgSurface, GranPalColors.textSecondary),
  success(GranPalColors.statusOkBg, GranPalColors.statusOk),
  warning(GranPalColors.statusWarningBg, GranPalColors.statusWarning),
  danger(GranPalColors.statusDangerBg, GranPalColors.statusDanger);

  const InfoCardTone(this.background, this.iconColor);

  final Color background;
  final Color iconColor;
}

/// Info Card (Figma 93:479), shared by doses and the reminder suggestion.
class GranPalInfoCard extends StatelessWidget {
  const GranPalInfoCard({
    super.key,
    required this.overline,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.tone = InfoCardTone.neutral,
    this.trailing,
    this.largeText = false,
  });

  final String overline;
  final String title;
  final String subtitle;
  final IconData icon;
  final InfoCardTone tone;
  final Widget? trailing;
  final bool largeText;

  @override
  Widget build(BuildContext context) {
    final border = tone == InfoCardTone.neutral
        ? Border.all(color: GranPalColors.borderSubtle)
        : null;

    return Container(
      padding: const EdgeInsets.all(GranPalSpacing.space16),
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(GranPalRadii.radius16),
        border: border,
      ),
      child: Row(
        children: [
          Icon(icon, size: GranPalSizes.icon, color: tone.iconColor),
          const SizedBox(width: GranPalSpacing.space12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  overline,
                  style: GranPalTextStyles.overline.copyWith(
                    color: GranPalColors.textSecondary,
                  ),
                ),
                const SizedBox(height: GranPalSpacing.space4),
                Text(
                  title,
                  style: GranPalTextStyles.title.copyWith(
                    color: GranPalColors.textPrimary,
                  ),
                ),
                const SizedBox(height: GranPalSpacing.space4),
                Text(
                  subtitle,
                  style:
                      (largeText
                              ? GranPalTextStyles.bodyLarge
                              : GranPalTextStyles.bodyDefault)
                          .copyWith(color: GranPalColors.textSecondary),
                ),
              ],
            ),
          ),
          if (trailing case final Widget accessory) ...[
            const SizedBox(width: GranPalSpacing.space12),
            accessory,
          ],
        ],
      ),
    );
  }
}
