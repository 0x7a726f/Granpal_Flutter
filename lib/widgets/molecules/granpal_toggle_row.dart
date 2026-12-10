import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';

/// Toggle Row (Figma 93:551): icon, title, subtitle and a Switch. The whole
/// 72 dp row is the touch target. Used on C8 and C9.
///
/// When [onChanged] is `null` the row is locked: the Switch shows its
/// Disabled look and nothing reacts, as for fall and SOS alerts on C9.
class GranPalToggleRow extends StatelessWidget {
  const GranPalToggleRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  static const double height = 72;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    return MergeSemantics(
      child: Material(
        color: GranPalColors.bgSurface,
        child: InkWell(
          onTap: change == null ? null : () => change(!value),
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
                  const SizedBox(width: GranPalSpacing.space16),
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
                        Text(
                          subtitle,
                          style: GranPalTextStyles.caption.copyWith(
                            color: GranPalColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: GranPalSpacing.space16),
                  Switch(value: value, onChanged: onChanged),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
