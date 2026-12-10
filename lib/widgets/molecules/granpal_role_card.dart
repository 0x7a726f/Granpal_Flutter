import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';

/// GranPal Role Card (Figma molecule 46:352): icon in a 64 dp green circle,
/// title and one-line description. Default is white; Pressed fills with
/// `state/pressed` while the finger is down.
class GranPalRoleCard extends StatelessWidget {
  const GranPalRoleCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final VoidCallback? onTap;

  /// Figma card height at the default font size; it grows with larger text.
  static const double minHeight = 244;
  static const double _iconCircle = 64;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: Material(
        color: GranPalColors.bgSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(GranPalRadii.radius20),
          side: const BorderSide(color: GranPalColors.borderSubtle),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          highlightColor: GranPalColors.statePressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: minHeight),
            child: Padding(
              padding: const EdgeInsets.all(GranPalSpacing.space24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: _iconCircle,
                    height: _iconCircle,
                    decoration: const BoxDecoration(
                      color: GranPalColors.stateSelected,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      icon,
                      size: GranPalSizes.icon,
                      color: GranPalColors.actionPrimary,
                    ),
                  ),
                  const SizedBox(height: GranPalSpacing.space12),
                  Text(
                    title,
                    style: GranPalTextStyles.title.copyWith(
                      color: GranPalColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: GranPalSpacing.space12),
                  Text(
                    description,
                    style: GranPalTextStyles.bodyDefault.copyWith(
                      color: GranPalColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
