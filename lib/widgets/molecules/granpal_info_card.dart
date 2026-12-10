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
    this.overline,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.tone = InfoCardTone.neutral,
    this.trailing,
    this.footer,
    this.largeText = false,
    this.onTap,
  });

  /// Small top line; Figma leaves it out on some cards (E5, call 112).
  final String? overline;
  final String title;
  final String subtitle;
  final IconData icon;
  final InfoCardTone tone;
  final Widget? trailing;

  /// Optional widget under the subtitle, such as a Status Badge on C3.
  final Widget? footer;
  final bool largeText;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.all(GranPalSpacing.space16),
      child: Row(
        children: [
          Icon(icon, size: GranPalSizes.icon, color: tone.iconColor),
          const SizedBox(width: GranPalSpacing.space12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (overline case final top?) ...[
                  Text(
                    top,
                    style: GranPalTextStyles.overline.copyWith(
                      color: GranPalColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: GranPalSpacing.space4),
                ],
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
                if (footer case final Widget below) ...[
                  const SizedBox(height: GranPalSpacing.space8),
                  below,
                ],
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
    return Material(
      color: tone.background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(GranPalRadii.radius16),
        side: tone == InfoCardTone.neutral
            ? const BorderSide(color: GranPalColors.borderSubtle)
            : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? content
          : Semantics(
              button: true,
              child: InkWell(onTap: onTap, child: content),
            ),
    );
  }
}
