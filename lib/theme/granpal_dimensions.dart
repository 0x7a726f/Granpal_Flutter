import 'package:material_ui/material_ui.dart';

/// GranPal spacing (Figma "01 · Tokens" → Dimensions, 4/8 grid).
abstract final class GranPalSpacing {
  static const double space0 = 0;
  static const double space4 = 4;
  static const double space8 = 8;
  static const double space12 = 12;
  static const double space16 = 16;
  static const double space24 = 24;
  static const double space32 = 32;

  /// Left and right margin of every screen (412 dp frame → 364 dp content).
  static const double screenMargin = space24;

  /// Vertical gap between form fields.
  static const double formFieldGap = space16;

  /// Padding to use around screen content.
  static const EdgeInsets screenPadding = EdgeInsets.symmetric(
    horizontal: screenMargin,
  );
}

/// GranPal corner radii (Figma `radius/*`).
abstract final class GranPalRadii {
  /// Fields, snackbar, menu rows, time picker hour and minute boxes.
  static const double radius12 = 12;

  /// Cards, pressed buttons.
  static const double radius16 = 16;

  /// Dialogs, time picker.
  static const double radius20 = 20;

  /// Fully rounded (pill) shapes: buttons, chips, badges, switches.
  static const double full = 999;
}

/// GranPal stroke widths (Figma `stroke/*`).
abstract final class GranPalStrokes {
  /// Default outline.
  static const double stroke1 = 1;

  /// Focused field outline and switch outline.
  static const double stroke2 = 2;
}

/// GranPal component sizes (Figma `size/*`).
abstract final class GranPalSizes {
  /// Standard Action Button height (caregiver screens).
  static const double button = 56;

  /// Large Action Button height (elder screens, 72 dp).
  static const double buttonLarge = 72;

  /// Icon button touch area.
  static const double iconButton = 48;

  /// SOS hold button diameter.
  static const double sos = 200;

  /// Standard icon.
  static const double icon = 24;

  /// Avatar (small) and avatar (large).
  static const double avatar = 40;
  static const double avatarLarge = 56;

  /// Large status icon (E5, C5).
  static const double statusIcon = 112;

  /// Figma phone frame size, used to compare the web preview with Figma.
  static const Size figmaFrame = Size(412, 917);
}
