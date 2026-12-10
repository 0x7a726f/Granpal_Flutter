import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';

/// Selection Option (Figma 41:352): one choice in a short list, such as
/// Daily / Weekly. Default is white. Selected has a `state/selected` fill and
/// a green check. Pressed shows a `state/pressed` fill while held.
class GranPalSelectionOption extends StatelessWidget {
  const GranPalSelectionOption({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  static const double height = 56;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Material(
        color: selected ? GranPalColors.stateSelected : GranPalColors.bgSurface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(
            Radius.circular(GranPalRadii.radius12),
          ),
        ),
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
                  Expanded(
                    child: Text(
                      label,
                      style: GranPalTextStyles.labelDefault.copyWith(
                        color: GranPalColors.textPrimary,
                      ),
                    ),
                  ),
                  if (selected) ...[
                    const SizedBox(width: GranPalSpacing.space8),
                    const ExcludeSemantics(
                      child: Icon(
                        Icons.check,
                        size: GranPalSizes.icon,
                        color: GranPalColors.actionPrimary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
