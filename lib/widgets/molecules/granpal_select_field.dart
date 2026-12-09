import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';

/// Select Field (Figma 49:754), used for the time and frequency controls.
class GranPalSelectField extends StatelessWidget {
  const GranPalSelectField({
    super.key,
    required this.label,
    required this.value,
    required this.onPressed,
    this.isOpen = false,
    this.showChevron = true,
  });

  final String label;
  final String value;
  final VoidCallback? onPressed;
  final bool isOpen;
  final bool showChevron;

  static const double height = 80;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(GranPalRadii.radius12),
      side: BorderSide(
        color: isOpen
            ? GranPalColors.actionPrimary
            : GranPalColors.borderDefault,
        width: isOpen ? GranPalStrokes.stroke2 : GranPalStrokes.stroke1,
      ),
    );

    return Opacity(
      opacity: onPressed == null ? 0.45 : 1,
      child: Semantics(
        button: true,
        enabled: onPressed != null,
        expanded: showChevron ? isOpen : null,
        child: Material(
          color: GranPalColors.bgSurface,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            canRequestFocus: onPressed != null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: height),
              child: Padding(
                padding: const EdgeInsets.all(GranPalSpacing.space16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            label,
                            style: GranPalTextStyles.caption.copyWith(
                              color: GranPalColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: GranPalSpacing.space4),
                          Text(
                            value,
                            style: GranPalTextStyles.bodyDefault.copyWith(
                              color: GranPalColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (showChevron)
                      Icon(
                        isOpen ? Icons.expand_less : Icons.expand_more,
                        size: GranPalSizes.icon,
                        color: GranPalColors.textSecondary,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
