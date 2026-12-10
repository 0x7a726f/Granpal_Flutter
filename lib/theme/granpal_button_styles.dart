import 'package:material_ui/material_ui.dart';

import 'granpal_colors.dart';
import 'granpal_dimensions.dart';
import 'granpal_text_styles.dart';

/// Figma Action Button property "Style" (component set 13:381).
enum ActionButtonStyle {
  /// Main task of the screen (green pill). "Save medication", "I've taken it".
  primary,

  /// Supporting action (green outline). "Add medication", "Call family".
  secondary,

  /// Low emphasis (green text only). "Cancel", "Remind me later".
  tertiary,

  /// Urgent help (red pill). "I need help", "Call 112".
  emergency,
}

/// Figma Action Button property "Size".
enum ActionButtonSize {
  /// 56 dp, Label/Default text. Caregiver screens.
  standard(GranPalSizes.button, GranPalTextStyles.labelDefault),

  /// 72 dp, Label/Large text. Elder screens (big buttons).
  large(GranPalSizes.buttonLarge, GranPalTextStyles.labelLarge);

  const ActionButtonSize(this.height, this.labelStyle);

  /// Minimum height of the button in dp.
  final double height;

  /// Text style of the label.
  final TextStyle labelStyle;
}

/// The colours of one Action Button style in its three Figma states.
class ActionButtonColors {
  const ActionButtonColors({
    required this.background,
    required this.foreground,
    required this.pressedBackground,
    required this.pressedForeground,
    required this.disabledBackground,
    required this.disabledForeground,
    this.outline,
    this.disabledOutline,
  });

  final Color background;
  final Color foreground;
  final Color pressedBackground;
  final Color pressedForeground;
  final Color disabledBackground;
  final Color disabledForeground;

  /// 1 dp outline (Secondary only).
  final Color? outline;
  final Color? disabledOutline;
}

/// Builds the Flutter [ButtonStyle] for every Figma Action Button variant.
///
/// Values read from Figma (Action Button 13:381, built on the Material 3
/// Button): 24 dp side padding, 8 dp between icon and label, fully rounded
/// at rest and 16 dp corners while pressed. The pressed state is a solid
/// colour change (no ripple), exactly as in Figma.
abstract final class GranPalButtonStyles {
  /// Padding inside every Action Button.
  static const EdgeInsets padding = EdgeInsets.symmetric(
    horizontal: GranPalSpacing.space24,
    vertical: GranPalSpacing.space8,
  );

  /// Padding of a compact Action Button with a leading icon: Material 3's
  /// 16 dp before the icon and 24 dp after the label. Used only where two
  /// buttons share a row and the 24 dp padding would wrap a label (C1).
  static const EdgeInsetsDirectional compactPadding =
      EdgeInsetsDirectional.fromSTEB(
        GranPalSpacing.space16,
        GranPalSpacing.space8,
        GranPalSpacing.space24,
        GranPalSpacing.space8,
      );

  /// Corner radius while the button is pressed.
  static const double pressedRadius = GranPalRadii.radius16;

  /// Size of an optional leading icon.
  static const double iconSize = GranPalSizes.icon;

  /// Colours per style, read from the Figma variants.
  static ActionButtonColors colorsFor(ActionButtonStyle style) {
    return switch (style) {
      // 13:181 / 13:189 / 13:198
      ActionButtonStyle.primary => const ActionButtonColors(
        background: GranPalColors.actionPrimary,
        foreground: GranPalColors.textOnAction,
        pressedBackground: GranPalColors.actionPrimaryPressed,
        pressedForeground: GranPalColors.textOnAction,
        disabledBackground: GranPalColors.disabledBg,
        disabledForeground: GranPalColors.disabledText,
      ),
      // 13:231 / 13:239 / 13:248 (no fill at rest, 1 dp green outline)
      ActionButtonStyle.secondary => const ActionButtonColors(
        background: Colors.transparent,
        foreground: GranPalColors.actionPrimary,
        pressedBackground: GranPalColors.statePressed,
        pressedForeground: GranPalColors.actionPrimaryPressed,
        disabledBackground: Colors.transparent,
        disabledForeground: GranPalColors.disabledText,
        outline: GranPalColors.actionPrimary,
        disabledOutline: GranPalColors.borderSubtle,
      ),
      // 13:281 / 13:289 / 13:298 (text only at rest, filled when disabled)
      ActionButtonStyle.tertiary => const ActionButtonColors(
        background: Colors.transparent,
        foreground: GranPalColors.actionPrimary,
        pressedBackground: GranPalColors.statePressed,
        pressedForeground: GranPalColors.actionPrimaryPressed,
        disabledBackground: GranPalColors.disabledBg,
        disabledForeground: GranPalColors.disabledText,
      ),
      // 13:331 / 13:339 / 13:348
      ActionButtonStyle.emergency => const ActionButtonColors(
        background: GranPalColors.emergency,
        foreground: GranPalColors.textOnEmergency,
        pressedBackground: GranPalColors.emergencyPressed,
        pressedForeground: GranPalColors.textOnEmergency,
        disabledBackground: GranPalColors.disabledBg,
        disabledForeground: GranPalColors.disabledText,
      ),
    };
  }

  /// The [ButtonStyle] of one Action Button variant.
  ///
  /// With [fullWidth] (the default, as on every Figma screen) the button
  /// fills the width it is given; inside a `Row`, wrap it in `Expanded`.
  /// The height is a minimum, so the label can grow with large system text.
  static ButtonStyle actionButton(
    ActionButtonStyle style, {
    ActionButtonSize size = ActionButtonSize.standard,
    bool fullWidth = true,
    bool compact = false,
  }) {
    final ActionButtonColors colors = colorsFor(style);

    Color foregroundFor(Set<WidgetState> states) {
      if (states.contains(WidgetState.disabled)) {
        return colors.disabledForeground;
      }
      if (states.contains(WidgetState.pressed)) {
        return colors.pressedForeground;
      }
      return colors.foreground;
    }

    return ButtonStyle(
      textStyle: WidgetStatePropertyAll<TextStyle>(size.labelStyle),
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return colors.disabledBackground;
        }
        if (states.contains(WidgetState.pressed)) {
          return colors.pressedBackground;
        }
        return colors.background;
      }),
      foregroundColor: WidgetStateProperty.resolveWith(foregroundFor),
      iconColor: WidgetStateProperty.resolveWith(foregroundFor),
      // Figma shows pressed as a solid colour, so there is no pressed overlay.
      // Hover and keyboard focus (not in Figma) get a light Material 3 layer
      // so they stay visible on the web preview and with a keyboard.
      overlayColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.pressed)) return Colors.transparent;
        if (states.contains(WidgetState.focused)) {
          return foregroundFor(states).withValues(alpha: 0.10);
        }
        if (states.contains(WidgetState.hovered)) {
          return foregroundFor(states).withValues(alpha: 0.08);
        }
        return Colors.transparent;
      }),
      side: WidgetStateProperty.resolveWith((states) {
        final Color? outline = states.contains(WidgetState.disabled)
            ? colors.disabledOutline
            : colors.outline;
        if (outline == null) return BorderSide.none;
        return BorderSide(color: outline, width: GranPalStrokes.stroke1);
      }),
      shape: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.pressed)) {
          return const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(pressedRadius)),
          );
        }
        return const StadiumBorder();
      }),
      elevation: const WidgetStatePropertyAll<double>(0),
      shadowColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      surfaceTintColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      padding: WidgetStatePropertyAll<EdgeInsetsGeometry>(
        compact ? compactPadding : padding,
      ),
      minimumSize: WidgetStatePropertyAll<Size>(
        Size(fullWidth ? double.infinity : 64, size.height),
      ),
      maximumSize: const WidgetStatePropertyAll<Size>(Size.infinite),
      iconSize: const WidgetStatePropertyAll<double>(iconSize),
      visualDensity: VisualDensity.standard,
      tapTargetSize: MaterialTapTargetSize.padded,
      splashFactory: NoSplash.splashFactory,
      alignment: Alignment.center,
    );
  }
}
