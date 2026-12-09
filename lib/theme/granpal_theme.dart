import 'package:material_ui/material_ui.dart';

import 'granpal_button_styles.dart';
import 'granpal_colors.dart';
import 'granpal_dimensions.dart';
import 'granpal_palette.dart';
import 'granpal_text_styles.dart';

/// The GranPal Material 3 theme (Palette B, Inter), applied to the whole app
/// in `main.dart`.
///
/// It maps the Figma tokens onto Flutter's Material 3 components, so standard
/// widgets (buttons, text fields, switches, dialogs, navigation bar, time
/// picker…) already look like the Figma "Our Assets" page. Values come from
/// the Figma variables and from the components they are bound to.
abstract final class GranPalTheme {
  /// Material draws a floating field label at 75 % of its style size.
  /// Figma's field label is Caption 14/20, so the style is enlarged by 1/0.75
  /// and appears at exactly 14/20 on screen.
  static const double floatingLabelScale = 0.75;

  /// Gap Material leaves around the label on an outlined field
  /// (`OutlineInputBorder.gapPadding`), also used before the error message.
  static const double _outlineLabelGap = 4;

  /// The only theme (Figma defines no dark mode).
  static ThemeData light() {
    final ColorScheme colorScheme = _colorScheme();
    final TextTheme textTheme = _textTheme();

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      textTheme: textTheme,
      fontFamily: GranPalTextStyles.fontFamily,
      scaffoldBackgroundColor: GranPalColors.bgScreen,
      dividerColor: GranPalColors.borderSubtle,
      disabledColor: GranPalColors.disabledText,
      // Same size and touch targets on the phone and on the desktop web
      // preview (desktop would otherwise use a compact density).
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      // Figma shows pressed items as a solid `state/pressed` fill, not a
      // ripple. Buttons set their own pressed colours in their styles.
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: GranPalColors.statePressed,
      iconTheme: const IconThemeData(
        color: GranPalColors.textPrimary,
        size: GranPalSizes.icon,
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: GranPalColors.actionPrimary,
        selectionColor: GranPalColors.statePressed,
        selectionHandleColor: GranPalColors.actionPrimary,
      ),
      // Action Button styles (Primary, Secondary, Tertiary; standard size)
      // for plain Material buttons. They size to their label: Material puts
      // its own dialog buttons side by side. Full-width buttons come from
      // GranPalActionButton.
      filledButtonTheme: FilledButtonThemeData(
        style: GranPalButtonStyles.actionButton(
          ActionButtonStyle.primary,
          fullWidth: false,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: GranPalButtonStyles.actionButton(
          ActionButtonStyle.primary,
          fullWidth: false,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: GranPalButtonStyles.actionButton(
          ActionButtonStyle.secondary,
          fullWidth: false,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: GranPalButtonStyles.actionButton(
          ActionButtonStyle.tertiary,
          fullWidth: false,
        ),
      ),
      iconButtonTheme: _iconButtonTheme(),
      inputDecorationTheme: _inputDecorationTheme(),
      switchTheme: _switchTheme(),
      dividerTheme: const DividerThemeData(
        color: GranPalColors.borderSubtle,
        thickness: GranPalStrokes.stroke1,
        space: GranPalStrokes.stroke1,
      ),
      cardTheme: const CardThemeData(
        color: GranPalColors.bgSurface,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(
            Radius.circular(GranPalRadii.radius16),
          ),
          side: BorderSide(
            color: GranPalColors.borderSubtle,
            width: GranPalStrokes.stroke1,
          ),
        ),
      ),
      appBarTheme: AppBarThemeData(
        backgroundColor: GranPalColors.bgScreen,
        foregroundColor: GranPalColors.textPrimary,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: 64,
        titleSpacing: GranPalSpacing.space24,
        titleTextStyle: GranPalTextStyles.title.copyWith(
          color: GranPalColors.textPrimary,
        ),
        iconTheme: const IconThemeData(
          color: GranPalColors.textPrimary,
          size: GranPalSizes.icon,
        ),
        actionsIconTheme: const IconThemeData(
          color: GranPalColors.textPrimary,
          size: GranPalSizes.icon,
        ),
        shape: const Border(
          bottom: BorderSide(
            color: GranPalColors.borderSubtle,
            width: GranPalStrokes.stroke1,
          ),
        ),
      ),
      navigationBarTheme: _navigationBarTheme(),
      dialogTheme: DialogThemeData(
        backgroundColor: GranPalColors.bgSurface,
        surfaceTintColor: Colors.transparent,
        shadowColor: GranPalPalette.warm900,
        elevation: 6,
        barrierColor: GranPalColors.bgScrim,
        insetPadding: const EdgeInsets.symmetric(
          horizontal: GranPalSpacing.space24,
          vertical: GranPalSpacing.space24,
        ),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(
            Radius.circular(GranPalRadii.radius20),
          ),
        ),
        titleTextStyle: GranPalTextStyles.title.copyWith(
          color: GranPalColors.textPrimary,
        ),
        contentTextStyle: GranPalTextStyles.bodyDefault.copyWith(
          color: GranPalColors.textSecondary,
        ),
        actionsPadding: const EdgeInsets.fromLTRB(
          GranPalSpacing.space24,
          0,
          GranPalSpacing.space24,
          GranPalSpacing.space24,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        modalBarrierColor: GranPalColors.bgScrim,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: GranPalColors.bgInverse,
        contentTextStyle: GranPalTextStyles.bodyDefault.copyWith(
          color: GranPalColors.textInverse,
        ),
        actionTextColor: GranPalColors.textInverseAction,
        closeIconColor: GranPalColors.textInverse,
        behavior: SnackBarBehavior.floating,
        elevation: 6,
        insetPadding: const EdgeInsets.fromLTRB(
          GranPalSpacing.screenMargin,
          5,
          GranPalSpacing.screenMargin,
          10,
        ),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(
            Radius.circular(GranPalRadii.radius12),
          ),
        ),
      ),
      listTileTheme: ListTileThemeData(
        tileColor: GranPalColors.bgSurface,
        selectedTileColor: GranPalColors.stateSelected,
        iconColor: GranPalColors.textSecondary,
        textColor: GranPalColors.textPrimary,
        selectedColor: GranPalColors.actionPrimary,
        titleTextStyle: GranPalTextStyles.labelDefault.copyWith(
          color: GranPalColors.textPrimary,
        ),
        subtitleTextStyle: GranPalTextStyles.caption.copyWith(
          color: GranPalColors.textSecondary,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: GranPalSpacing.space16,
        ),
        minVerticalPadding: GranPalSpacing.space16,
        horizontalTitleGap: GranPalSpacing.space12,
        minLeadingWidth: GranPalSizes.icon,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(
            Radius.circular(GranPalRadii.radius12),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: GranPalColors.bgSurface,
        surfaceTintColor: Colors.transparent,
        side: const BorderSide(
          color: GranPalColors.borderSubtle,
          width: GranPalStrokes.stroke1,
        ),
        shape: const StadiumBorder(),
        labelStyle: GranPalTextStyles.bodyLarge.copyWith(
          color: GranPalColors.textPrimary,
        ),
        iconTheme: const IconThemeData(
          color: GranPalColors.textSecondary,
          size: 20,
        ),
      ),
      timePickerTheme: _timePickerTheme(),
    );
  }

  static ColorScheme _colorScheme() {
    return const ColorScheme(
      brightness: Brightness.light,
      primary: GranPalColors.actionPrimary,
      onPrimary: GranPalColors.textOnAction,
      primaryContainer: GranPalColors.stateSelected,
      onPrimaryContainer: GranPalColors.actionPrimaryPressed,
      secondary: GranPalColors.textSecondary,
      onSecondary: GranPalColors.textOnAction,
      secondaryContainer: GranPalColors.stateSelected,
      onSecondaryContainer: GranPalColors.actionPrimaryPressed,
      tertiary: GranPalColors.brandAccent,
      onTertiary: GranPalPalette.warm900,
      tertiaryContainer: GranPalColors.bgWarm,
      onTertiaryContainer: GranPalColors.textPrimary,
      error: GranPalColors.statusDanger,
      onError: GranPalColors.textOnEmergency,
      errorContainer: GranPalColors.statusDangerBg,
      onErrorContainer: GranPalColors.emergencyPressed,
      surface: GranPalColors.bgSurface,
      onSurface: GranPalColors.textPrimary,
      onSurfaceVariant: GranPalColors.textSecondary,
      surfaceDim: GranPalPalette.warm100,
      surfaceBright: GranPalPalette.warm0,
      surfaceContainerLowest: GranPalPalette.warm0,
      surfaceContainerLow: GranPalPalette.warm50,
      surfaceContainer: GranPalPalette.warm100,
      surfaceContainerHigh: GranPalPalette.warm100,
      surfaceContainerHighest: GranPalPalette.warm200,
      outline: GranPalColors.borderDefault,
      outlineVariant: GranPalColors.borderSubtle,
      shadow: GranPalPalette.warm900,
      scrim: GranPalPalette.warm900,
      inverseSurface: GranPalColors.bgInverse,
      onInverseSurface: GranPalColors.textInverse,
      inversePrimary: GranPalColors.textInverseAction,
      surfaceTint: Colors.transparent,
    );
  }

  /// Material text roles → Figma text styles, as noted on the Figma Tokens
  /// page ("Flutter: displaySmall", "Flutter: headlineMedium"…).
  ///
  /// Figma has one size per role, so every Material size of a role uses it
  /// (all display sizes are Display, all headline sizes are Headline).
  /// Figma lists both Overline and Label/Small as `labelMedium`; here
  /// Label/Small is `labelMedium` and Overline is `labelSmall`, so no
  /// Material text is ever smaller than 14 dp. Label/Large (72 dp button
  /// labels) has no Material role: use [GranPalTextStyles.labelLarge].
  static TextTheme _textTheme() {
    const TextTheme base = TextTheme(
      displayLarge: GranPalTextStyles.display,
      displayMedium: GranPalTextStyles.display,
      displaySmall: GranPalTextStyles.display,
      headlineLarge: GranPalTextStyles.headline,
      headlineMedium: GranPalTextStyles.headline,
      headlineSmall: GranPalTextStyles.headline,
      titleLarge: GranPalTextStyles.title,
      titleMedium: GranPalTextStyles.labelDefault,
      titleSmall: GranPalTextStyles.labelSmall,
      bodyLarge: GranPalTextStyles.bodyLarge,
      bodyMedium: GranPalTextStyles.bodyDefault,
      bodySmall: GranPalTextStyles.caption,
      labelLarge: GranPalTextStyles.labelDefault,
      labelMedium: GranPalTextStyles.labelSmall,
      labelSmall: GranPalTextStyles.overline,
    );
    return base.apply(
      bodyColor: GranPalColors.textPrimary,
      displayColor: GranPalColors.textPrimary,
    );
  }

  /// Text Field (49:732) look for every Material text field.
  static InputDecorationThemeData _inputDecorationTheme() {
    Color labelColor(Set<WidgetState> states) {
      if (states.contains(WidgetState.disabled)) {
        return GranPalColors.disabledText;
      }
      if (states.contains(WidgetState.error)) return GranPalColors.statusDanger;
      return GranPalColors.textSecondary;
    }

    OutlineInputBorder outline(Color color, double width) {
      return OutlineInputBorder(
        borderRadius: const BorderRadius.all(
          Radius.circular(GranPalRadii.radius12),
        ),
        borderSide: BorderSide(color: color, width: width),
      );
    }

    final WidgetStateColor iconColor = WidgetStateColor.resolveWith(labelColor);

    return InputDecorationThemeData(
      filled: true,
      fillColor: GranPalColors.bgSurface,
      hoverColor: Colors.transparent,
      focusColor: Colors.transparent,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      // 16 dp from the field edge to the text: 12 dp padding + 4 dp gap that
      // Material adds next to the outline label.
      contentPadding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
      labelStyle: WidgetStateTextStyle.resolveWith(
        (states) =>
            GranPalTextStyles.bodyDefault.copyWith(color: labelColor(states)),
      ),
      floatingLabelStyle: WidgetStateTextStyle.resolveWith(
        (states) => GranPalTextStyles.caption.copyWith(
          fontSize: GranPalTextStyles.caption.fontSize! / floatingLabelScale,
          color: labelColor(states),
        ),
      ),
      hintStyle: WidgetStateTextStyle.resolveWith(
        (states) => GranPalTextStyles.bodyDefault.copyWith(
          color: states.contains(WidgetState.disabled)
              ? GranPalColors.disabledText
              : GranPalColors.textSecondary,
        ),
      ),
      helperStyle: GranPalTextStyles.caption.copyWith(
        color: GranPalColors.textSecondary,
      ),
      errorStyle: GranPalTextStyles.caption.copyWith(
        color: GranPalColors.statusDanger,
      ),
      // Long messages wrap instead of being cut off.
      helperMaxLines: 3,
      errorMaxLines: 3,
      // Error message 8 dp under the field and 8 dp below it (the Error
      // state is 92 dp high), starting at the field's left edge as in Figma.
      // The −4 cancels the 4 dp gap Material adds before the message.
      supportingTextPadding: const EdgeInsetsDirectional.only(
        start: -_outlineLabelGap,
        top: GranPalSpacing.space8,
        end: -_outlineLabelGap,
        bottom: GranPalSpacing.space8,
      ),
      iconColor: iconColor,
      prefixIconColor: iconColor,
      suffixIconColor: iconColor,
      border: outline(GranPalColors.borderDefault, GranPalStrokes.stroke1),
      enabledBorder: outline(
        GranPalColors.borderDefault,
        GranPalStrokes.stroke1,
      ),
      focusedBorder: outline(
        GranPalColors.actionPrimary,
        GranPalStrokes.stroke2,
      ),
      errorBorder: outline(GranPalColors.statusDanger, GranPalStrokes.stroke1),
      // Not drawn in Figma: a focused field with an error keeps the 2 dp
      // focus width in red.
      focusedErrorBorder: outline(
        GranPalColors.statusDanger,
        GranPalStrokes.stroke2,
      ),
      disabledBorder: outline(
        GranPalColors.borderSubtle,
        GranPalStrokes.stroke1,
      ),
    );
  }

  /// Icon Button (13:400): 48 dp circle, 24 dp icon in `text/primary`,
  /// `state/pressed` fill while pressed, `disabled/text` icon when disabled.
  static IconButtonThemeData _iconButtonTheme() {
    return IconButtonThemeData(
      style: ButtonStyle(
        fixedSize: const WidgetStatePropertyAll<Size>(
          Size.square(GranPalSizes.iconButton),
        ),
        minimumSize: const WidgetStatePropertyAll<Size>(
          Size.square(GranPalSizes.iconButton),
        ),
        padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
          EdgeInsets.zero,
        ),
        iconSize: const WidgetStatePropertyAll<double>(GranPalSizes.icon),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? GranPalColors.disabledText
              : GranPalColors.textPrimary,
        ),
        iconColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? GranPalColors.disabledText
              : GranPalColors.textPrimary,
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.pressed)
              ? GranPalColors.statePressed
              : Colors.transparent,
        ),
        overlayColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
        shape: const WidgetStatePropertyAll<OutlinedBorder>(CircleBorder()),
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.padded,
        splashFactory: NoSplash.splashFactory,
      ),
    );
  }

  /// Switch (92:443): Material 3 size (52 × 32), recoloured with our tokens.
  static SwitchThemeData _switchTheme() {
    return SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        final bool on = states.contains(WidgetState.selected);
        if (states.contains(WidgetState.disabled)) {
          return on ? GranPalColors.bgSurface : GranPalColors.disabledBg;
        }
        return on ? GranPalColors.textOnAction : GranPalColors.borderDefault;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        final bool on = states.contains(WidgetState.selected);
        if (!on) return GranPalColors.bgSurface;
        return states.contains(WidgetState.disabled)
            ? GranPalColors.disabledBg
            : GranPalColors.actionPrimary;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.transparent;
        return states.contains(WidgetState.disabled)
            ? GranPalColors.disabledBg
            : GranPalColors.borderDefault;
      }),
      trackOutlineWidth: const WidgetStatePropertyAll<double>(
        GranPalStrokes.stroke2,
      ),
    );
  }

  /// Navigation Item (41:393) and Bottom Navigation (46:605): 80 dp high,
  /// 64 × 32 indicator in `state/selected`, Caption labels.
  static NavigationBarThemeData _navigationBarTheme() {
    return NavigationBarThemeData(
      height: 80,
      backgroundColor: GranPalColors.bgSurface,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      indicatorColor: GranPalColors.stateSelected,
      indicatorShape: const StadiumBorder(),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      overlayColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => GranPalTextStyles.caption.copyWith(
          color: states.contains(WidgetState.selected)
              ? GranPalColors.actionPrimary
              : GranPalColors.textSecondary,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: GranPalSizes.icon,
          color: states.contains(WidgetState.selected)
              ? GranPalColors.actionPrimary
              : GranPalColors.textSecondary,
        ),
      ),
    );
  }

  /// Time Picker (49:814): Material 3 time picker recoloured with our tokens.
  /// Hour and minute use Display; the selected one has a `state/selected`
  /// fill and a 2 dp `action/primary` outline (Material's focused field).
  static TimePickerThemeData _timePickerTheme() {
    return TimePickerThemeData(
      backgroundColor: GranPalColors.bgSurface,
      elevation: 6,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(GranPalRadii.radius20)),
      ),
      helpTextStyle: GranPalTextStyles.caption.copyWith(
        color: GranPalColors.textPrimary,
      ),
      hourMinuteShape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(GranPalRadii.radius12)),
      ),
      hourMinuteColor: WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? GranPalColors.stateSelected
            : GranPalColors.bgScreen,
      ),
      hourMinuteTextColor: GranPalColors.textPrimary,
      hourMinuteTextStyle: GranPalTextStyles.display,
      timeSelectorSeparatorColor: const WidgetStatePropertyAll<Color>(
        GranPalColors.textPrimary,
      ),
      timeSelectorSeparatorTextStyle: const WidgetStatePropertyAll<TextStyle>(
        GranPalTextStyles.display,
      ),
      dialBackgroundColor: GranPalColors.bgScreen,
      dialHandColor: GranPalColors.actionPrimary,
      dialTextColor: WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? GranPalColors.textOnAction
            : GranPalColors.textPrimary,
      ),
      dialTextStyle: GranPalTextStyles.bodyDefault,
      entryModeIconColor: GranPalColors.textSecondary,
      cancelButtonStyle: _timePickerActionStyle(),
      confirmButtonStyle: _timePickerActionStyle(),
      inputDecorationTheme: _timePickerInputTheme(),
    );
  }

  /// Hour and minute boxes when typing the time (Figma 49:814): 12 dp
  /// corners, no outline, 2 dp `action/primary` outline on the selected box.
  /// The fill comes from `hourMinuteColor` above.
  static InputDecorationThemeData _timePickerInputTheme() {
    OutlineInputBorder outline(Color color, double width) {
      return OutlineInputBorder(
        borderRadius: const BorderRadius.all(
          Radius.circular(GranPalRadii.radius12),
        ),
        borderSide: BorderSide(color: color, width: width),
      );
    }

    return InputDecorationThemeData(
      contentPadding: EdgeInsets.zero,
      filled: true,
      focusColor: Colors.transparent,
      hoverColor: Colors.transparent,
      supportingTextPadding: EdgeInsetsDirectional.zero,
      hintStyle: GranPalTextStyles.display.copyWith(
        color: GranPalColors.disabledText,
      ),
      // Material shows no message for a wrong hour, only the red outline.
      errorStyle: const TextStyle(fontSize: 0, height: 1),
      border: outline(Colors.transparent, GranPalStrokes.stroke1),
      enabledBorder: outline(Colors.transparent, GranPalStrokes.stroke1),
      focusedBorder: outline(
        GranPalColors.actionPrimary,
        GranPalStrokes.stroke2,
      ),
      errorBorder: outline(GranPalColors.statusDanger, GranPalStrokes.stroke2),
      focusedErrorBorder: outline(
        GranPalColors.statusDanger,
        GranPalStrokes.stroke2,
      ),
    );
  }

  /// "Cancel" and "OK" in the time picker: green Label/Default text buttons.
  static ButtonStyle _timePickerActionStyle() {
    return ButtonStyle(
      foregroundColor: const WidgetStatePropertyAll<Color>(
        GranPalColors.actionPrimary,
      ),
      textStyle: const WidgetStatePropertyAll<TextStyle>(
        GranPalTextStyles.labelDefault,
      ),
      padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
        EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      ),
      // 10 + 24 + 10 dp, as in Figma (not the 56 dp Action Button height).
      minimumSize: const WidgetStatePropertyAll<Size>(Size(48, 44)),
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.pressed)
            ? GranPalColors.statePressed
            : Colors.transparent,
      ),
      overlayColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      shape: const WidgetStatePropertyAll<OutlinedBorder>(StadiumBorder()),
      splashFactory: NoSplash.splashFactory,
    );
  }
}
