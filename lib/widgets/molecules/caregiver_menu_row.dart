import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';

/// C6 menu rows keep the 80 dp reference height and grow with text scaling.
class CaregiverMenuRow extends StatelessWidget {
  const CaregiverMenuRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: GranPalColors.bgSurface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(GranPalRadii.radius12),
      side: const BorderSide(color: GranPalColors.borderSubtle),
    ),
    clipBehavior: Clip.antiAlias,
    child: Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 80),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: GranPalSpacing.space16,
              vertical: GranPalSpacing.space12,
            ),
            child: Row(
              children: [
                Icon(icon, color: GranPalColors.actionPrimary),
                const SizedBox(width: GranPalSpacing.space12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: GranPalTextStyles.title),
                      Text(subtitle, style: GranPalTextStyles.bodyDefault),
                    ],
                  ),
                ),
                const SizedBox(width: GranPalSpacing.space8),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
