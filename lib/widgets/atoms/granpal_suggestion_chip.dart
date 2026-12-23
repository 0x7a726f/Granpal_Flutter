import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';

/// Suggestion Chip (Figma atom 92:462): 44 dp high pill, 20 dp mic icon, and
/// Body/Large text.
///
/// Figma describes these as static recognition hints; per `plan.md` and
/// `todo.md` (Stage 11), they also work as buttons in Phase 3 so Grandpa can
/// tap a phrase if the microphone is unavailable. The pill stays 44 dp, but
/// the touch area around it is at least 48 dp ([GranPalTapTarget]).
class GranPalSuggestionChip extends StatelessWidget {
  const GranPalSuggestionChip({
    super.key,
    required this.label,
    this.onTap,
    this.icon = Icons.mic_none,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData icon;

  /// Figma Suggestion Chip height (Material's default chip is 32 dp).
  static const double minHeight = 44;

  /// Figma mic icon inside the chip.
  static const double iconSize = 20;

  @override
  Widget build(BuildContext context) {
    final chipTheme = ChipTheme.of(context);
    final background = chipTheme.backgroundColor ?? GranPalColors.bgSurface;
    final side =
        chipTheme.side ??
        const BorderSide(
          color: GranPalColors.borderSubtle,
          width: GranPalStrokes.stroke1,
        );
    final shape = chipTheme.shape ?? const StadiumBorder();
    final labelStyle =
        chipTheme.labelStyle ??
        GranPalTextStyles.bodyLarge.copyWith(color: GranPalColors.textPrimary);
    final iconColor = chipTheme.iconTheme?.color ?? GranPalColors.textSecondary;
    final resolvedIconSize = chipTheme.iconTheme?.size ?? iconSize;
    final enabled = onTap != null;

    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: minHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: GranPalSpacing.space16,
          vertical: GranPalSpacing.space8,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: resolvedIconSize,
              color: enabled ? iconColor : GranPalColors.disabledText,
            ),
            const SizedBox(width: GranPalSpacing.space8),
            Flexible(
              child: Text(
                label,
                style: enabled
                    ? labelStyle
                    : labelStyle.copyWith(color: GranPalColors.disabledText),
              ),
            ),
          ],
        ),
      ),
    );

    final outlinedShape = shape.copyWith(side: side);

    final pill = Material(
      color: background,
      shape: outlinedShape,
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? content
          : InkWell(
              onTap: onTap,
              excludeFromSemantics: true,
              customBorder: outlinedShape,
              highlightColor: GranPalColors.statePressed,
              splashFactory: NoSplash.splashFactory,
              child: content,
            ),
    );

    return Semantics(
      button: enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: GranPalTapTarget.minOf(context),
          ),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: 1,
            heightFactor: 1,
            child: pill,
          ),
        ),
      ),
    );
  }
}
