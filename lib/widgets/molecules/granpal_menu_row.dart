import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';

/// Menu Row (Figma 41:377): icon, title, optional subtitle and a chevron.
/// Used in the C6 Menu List and as "Add a person" in the C1a Elder Selector.
///
/// States: Default (white), Pressed (`state/pressed` while held) and
/// Disabled (45 % opacity, when [onTap] is `null`).
class GranPalMenuRow extends StatelessWidget {
  const GranPalMenuRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  /// Figma row height at the default text size; the row grows when the
  /// text is larger or wraps.
  static const double height = 80;

  @override
  Widget build(BuildContext context) {
    final row = Material(
      color: GranPalColors.bgSurface,
      borderRadius: BorderRadius.circular(GranPalRadii.radius12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        highlightColor: GranPalColors.statePressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: height),
          child: Padding(
            padding: const EdgeInsets.all(GranPalSpacing.space16),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: GranPalSizes.icon,
                  color: GranPalColors.textSecondary,
                ),
                const SizedBox(width: GranPalSpacing.space12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: GranPalTextStyles.labelDefault.copyWith(
                          color: GranPalColors.textPrimary,
                        ),
                      ),
                      if (subtitle case final String below) ...[
                        // Figma lists an 8 dp gap, which does not fit its own
                        // 80 dp row; 4 dp keeps the row at 80 dp.
                        const SizedBox(height: GranPalSpacing.space4),
                        Text(
                          below,
                          style: GranPalTextStyles.caption.copyWith(
                            color: GranPalColors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: GranPalSpacing.space12),
                const Icon(
                  Icons.chevron_right,
                  size: GranPalSizes.icon,
                  color: GranPalColors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: onTap == null ? Opacity(opacity: 0.45, child: row) : row,
    );
  }
}
