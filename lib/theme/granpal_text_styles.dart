import 'package:material_ui/material_ui.dart';

/// GranPal text styles (Figma "01 · Tokens" → Typography, 10 text styles).
///
/// All styles use Inter, bundled in `assets/fonts/inter/`. Sizes and line
/// heights are in dp, exactly as in Figma. Flutter sets line height as a
/// multiple of the font size, so `height` is `lineHeight / fontSize`.
/// Letter spacing in Figma is a percentage of the font size (−1 % for Display
/// and Headline, +4 % for Overline); Flutter needs dp, so it is converted.
///
/// Colours are not part of the styles (same as in Figma): the theme and the
/// widgets add them.
abstract final class GranPalTextStyles {
  /// Font family name registered in `pubspec.yaml`.
  static const String fontFamily = 'Inter';

  /// Display · Bold 36/44 · −1 %. SOS label, large time digits.
  static const TextStyle display = TextStyle(
    fontFamily: fontFamily,
    fontSize: 36,
    height: 44 / 36,
    fontWeight: FontWeight.w700,
    letterSpacing: 36 * -0.01,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Headline · Bold 28/36 · −1 %. Screen headlines.
  static const TextStyle headline = TextStyle(
    fontFamily: fontFamily,
    fontSize: 28,
    height: 36 / 28,
    fontWeight: FontWeight.w700,
    letterSpacing: 28 * -0.01,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Title · Semi Bold 20/28. App bar, card and dialog titles.
  static const TextStyle title = TextStyle(
    fontFamily: fontFamily,
    fontSize: 20,
    height: 28 / 20,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Body/Large · Regular 18/26. Body text on older-adult (elder) screens.
  static const TextStyle bodyLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 18,
    height: 26 / 18,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Body/Default · Regular 16/24. Caregiver body text and field values.
  static const TextStyle bodyDefault = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    height: 24 / 16,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Label/Large · Semi Bold 20/28. Labels of large 72 dp buttons.
  static const TextStyle labelLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 20,
    height: 28 / 20,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Label/Default · Semi Bold 16/24. Labels of 56 dp buttons, list titles.
  static const TextStyle labelDefault = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    height: 24 / 16,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Label/Small · Semi Bold 14/20. Badges, status bar time.
  static const TextStyle labelSmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Caption · Regular 14/20. Supporting text, navigation and field labels.
  static const TextStyle caption = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Overline · Semi Bold 14/20 · +4 %. Section labels.
  ///
  /// Figma sets this style to upper case. GranPal keeps the text as written,
  /// on purpose ("08:00 · Scheduled dose"), so widgets pass it unchanged.
  /// The README lists this under "Differences from Phase 2 Prototype".
  static const TextStyle overline = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w600,
    letterSpacing: 14 * 0.04,
    leadingDistribution: TextLeadingDistribution.even,
  );
}
