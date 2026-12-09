import 'package:material_ui/material_ui.dart';

import 'granpal_palette.dart';

/// GranPal semantic colour roles (Figma "01 · Tokens" → Color, node 71:910).
///
/// Widgets use these names, never raw hex values. Each role points to a
/// primitive in [GranPalPalette], with the same name as the Figma variable
/// (for example `action/primary` → [actionPrimary]).
abstract final class GranPalColors {
  // bg
  /// `bg/screen` → warm/50. Background of every screen.
  static const Color bgScreen = GranPalPalette.warm50;

  /// `bg/surface` → warm/0. Cards, fields, dialogs, bottom navigation.
  static const Color bgSurface = GranPalPalette.warm0;

  /// `bg/warm` → peach/100. Warm highlighted areas.
  static const Color bgWarm = GranPalPalette.peach100;

  /// `bg/inverse` → warm/800. Snackbar background.
  static const Color bgInverse = GranPalPalette.warm800;

  /// `bg/scrim` → overlay/scrim (warm/900 at 48 %). Behind dialogs.
  static const Color bgScrim = Color(0x7A24160F);

  // text
  /// `text/primary` → warm/800. Main text.
  static const Color textPrimary = GranPalPalette.warm800;

  /// `text/secondary` → warm/600. Supporting text, labels, placeholders.
  static const Color textSecondary = GranPalPalette.warm600;

  /// `text/on-action` → warm/0. Text and icons on green buttons.
  static const Color textOnAction = GranPalPalette.warm0;

  /// `text/on-emergency` → warm/0. Text and icons on red buttons.
  static const Color textOnEmergency = GranPalPalette.warm0;

  /// `text/inverse` → warm/0. Text on [bgInverse].
  static const Color textInverse = GranPalPalette.warm0;

  /// `text/inverse-action` → green/300. Actions on [bgInverse].
  static const Color textInverseAction = GranPalPalette.green300;

  // border
  /// `border/default` → warm/500. Field outlines.
  static const Color borderDefault = GranPalPalette.warm500;

  /// `border/subtle` → warm/200. Card outlines and dividers.
  static const Color borderSubtle = GranPalPalette.warm200;

  // action
  /// `action/primary` → green/700. Main buttons, focus, active items.
  static const Color actionPrimary = GranPalPalette.green700;

  /// `action/primary-pressed` → green/800. Main button while pressed.
  static const Color actionPrimaryPressed = GranPalPalette.green800;

  // state
  /// `state/selected` → green/100. Selected items (navigation indicator).
  static const Color stateSelected = GranPalPalette.green100;

  /// `state/pressed` → green/200. Pressed light surfaces.
  static const Color statePressed = GranPalPalette.green200;

  // status
  /// `status/ok` → green/700.
  static const Color statusOk = GranPalPalette.green700;

  /// `status/ok-bg` → green/50.
  static const Color statusOkBg = GranPalPalette.green50;

  /// `status/warning` → amber/800.
  static const Color statusWarning = GranPalPalette.amber800;

  /// `status/warning-bg` → amber/50.
  static const Color statusWarningBg = GranPalPalette.amber50;

  /// `status/danger` → red/700. Errors.
  static const Color statusDanger = GranPalPalette.red700;

  /// `status/danger-bg` → red/50.
  static const Color statusDangerBg = GranPalPalette.red50;

  /// `status/neutral-bg` → warm/100.
  static const Color statusNeutralBg = GranPalPalette.warm100;

  // emergency
  /// `emergency` → red/700. SOS and "I need help".
  static const Color emergency = GranPalPalette.red700;

  /// `emergency-pressed` → red/800.
  static const Color emergencyPressed = GranPalPalette.red800;

  // disabled
  /// `disabled/bg` → warm/200.
  static const Color disabledBg = GranPalPalette.warm200;

  /// `disabled/text` → warm/500.
  static const Color disabledText = GranPalPalette.warm500;

  // brand
  /// `brand/accent` → coral/500.
  static const Color brandAccent = GranPalPalette.coral500;

  // map (location card drawing)
  /// `map/base` → warm/200.
  static const Color mapBase = GranPalPalette.warm200;

  /// `map/road` → warm/0.
  static const Color mapRoad = GranPalPalette.warm0;

  /// `map/park` → green/100.
  static const Color mapPark = GranPalPalette.green100;
}
