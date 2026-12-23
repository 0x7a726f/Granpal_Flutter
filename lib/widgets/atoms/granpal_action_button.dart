import 'dart:math' as math;

import 'package:flutter/widget_previews.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';

/// GranPal Action Button (Figma atom `GranPal/Action Button`, 13:381).
///
/// One widget for all 24 Figma variants:
/// * [style]: Primary, Secondary, Tertiary or Emergency.
/// * [size]: Standard (56 dp, caregiver) or Large (72 dp, elder).
/// * state: Default, Pressed (while the finger is down) and Disabled
///   (when [onPressed] is `null`; a disabled button ignores taps).
///
/// Like every Figma screen, the button fills the available width. Inside a
/// `Row` (C1 "View alerts" / "Call Grandpa"), wrap each one in `Expanded`.
/// Set [fullWidth] to `false` for a button as wide as its label.
class GranPalActionButton extends StatelessWidget {
  const GranPalActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.style = ActionButtonStyle.primary,
    this.size = ActionButtonSize.standard,
    this.icon,
    this.fullWidth = true,
    this.compact = false,
  });

  /// Button text, in sentence case ("Save medication").
  final String label;

  /// Called on tap. `null` shows the Disabled state.
  final VoidCallback? onPressed;

  /// Figma "Style" property.
  final ActionButtonStyle style;

  /// Figma "Size" property.
  final ActionButtonSize size;

  /// Optional leading icon, 24 dp, 8 dp before the label (Figma "Show icon").
  final IconData? icon;

  /// Whether the button fills the available width (default, as in Figma).
  final bool fullWidth;

  /// 16 dp instead of 24 dp before the icon, so two buttons fit side by
  /// side on a narrow phone (see [GranPalButtonStyles.compactPadding]).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final ButtonStyle buttonStyle =
        GranPalButtonStyles.actionButton(
          style,
          size: size,
          fullWidth: fullWidth,
          compact: compact,
        ).copyWith(
          // A little higher on small phones, to stay 48 dp on the real screen.
          minimumSize: WidgetStatePropertyAll<Size>(
            Size(
              fullWidth ? double.infinity : 64,
              math.max(size.height, GranPalTapTarget.minOf(context)),
            ),
          ),
        );
    final Widget text = Text(label, textAlign: TextAlign.center);
    final Widget? leading = icon == null ? null : Icon(icon);

    // The Material base widget matches the Figma role (filled, outlined or
    // text button); [buttonStyle] sets every colour, size and shape.
    switch (style) {
      case ActionButtonStyle.primary:
      case ActionButtonStyle.emergency:
        return leading == null
            ? FilledButton(
                onPressed: onPressed,
                style: buttonStyle,
                child: text,
              )
            : FilledButton.icon(
                onPressed: onPressed,
                style: buttonStyle,
                icon: leading,
                label: text,
              );
      case ActionButtonStyle.secondary:
        return leading == null
            ? OutlinedButton(
                onPressed: onPressed,
                style: buttonStyle,
                child: text,
              )
            : OutlinedButton.icon(
                onPressed: onPressed,
                style: buttonStyle,
                icon: leading,
                label: text,
              );
      case ActionButtonStyle.tertiary:
        return leading == null
            ? TextButton(onPressed: onPressed, style: buttonStyle, child: text)
            : TextButton.icon(
                onPressed: onPressed,
                style: buttonStyle,
                icon: leading,
                label: text,
              );
    }
  }
}

/// All Action Button variants, laid out like the Figma component set:
/// rows = style and size, columns = Default, Disabled.
/// Press and hold a button in the preview to see its Pressed state.
@Preview(
  name: 'Action Button · all variants',
  group: 'Atoms',
  size: Size(412, 917),
)
Widget granPalActionButtonPreview() {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: GranPalTheme.light(),
    home: Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
        children: [
          for (final ActionButtonStyle style in ActionButtonStyle.values)
            for (final ActionButtonSize size in ActionButtonSize.values)
              Padding(
                padding: const EdgeInsets.only(bottom: GranPalSpacing.space16),
                child: Row(
                  children: [
                    Expanded(
                      child: GranPalActionButton(
                        label: 'Default',
                        style: style,
                        size: size,
                        onPressed: () {},
                      ),
                    ),
                    const SizedBox(width: GranPalSpacing.space12),
                    Expanded(
                      child: GranPalActionButton(
                        label: 'Disabled',
                        style: style,
                        size: size,
                        onPressed: null,
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    ),
  );
}
