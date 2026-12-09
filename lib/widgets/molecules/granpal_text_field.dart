import 'package:flutter/services.dart';
import 'package:flutter/widget_previews.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';

/// GranPal Text Field (Figma molecule `GranPal/Text Field`, 49:732).
///
/// An outlined Material 3 text field with the label always on the outline,
/// as in Figma. Its five Figma states come from normal use:
/// * Empty (49:669): no text yet, the [hint] is shown.
/// * Focused (49:680): while typing, 2 dp green outline.
/// * Filled (49:692): has text, not focused.
/// * Error (49:703): [errorText] is set → red outline, label and caret,
///   error icon, and the message under the field.
/// * Disabled (49:720): [enabled] is `false` → pale outline and text,
///   cannot be edited.
///
/// Size, as on the Figma screens (C4, C1b, C7a): the box is 80 dp high with
/// the text 16 dp from the top. In the Error state the box is 56 dp and the
/// message sits 8 dp below it (92 dp in total).
class GranPalTextField extends StatelessWidget {
  const GranPalTextField({
    super.key,
    required this.label,
    this.hint,
    this.controller,
    this.focusNode,
    this.errorText,
    this.enabled = true,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.sentences,
    this.inputFormatters,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
  });

  /// Label on the outline ("Medication name").
  final String label;

  /// Placeholder shown while the field is empty ("Enter medication name").
  final String? hint;

  /// Holds the text. Create it in the screen's `State` and dispose it there.
  final TextEditingController? controller;

  final FocusNode? focusNode;

  /// Error message under the field. `null` means no error.
  final String? errorText;

  /// `false` shows the Disabled state.
  final bool enabled;

  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// Height of the field box without an error.
  static const double height = 80;

  /// Height of the field box in the Error state.
  static const double errorBoxHeight = 56;

  /// Padding around the text. The left 12 dp plus Material's 4 dp gap put
  /// the text 16 dp from the edge, like the label.
  static const EdgeInsets _padding = EdgeInsets.fromLTRB(12, 16, 12, 40);
  static const EdgeInsets _errorPadding = EdgeInsets.fromLTRB(12, 16, 12, 16);

  @override
  Widget build(BuildContext context) {
    final bool hasError = errorText != null;
    final Color textColor = !enabled
        ? GranPalColors.disabledText
        : hasError
        ? GranPalColors.statusDanger
        : GranPalColors.textPrimary;

    return TextField(
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      autofocus: autofocus,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      textCapitalization: textCapitalization,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      maxLines: 1,
      style: GranPalTextStyles.bodyDefault.copyWith(color: textColor),
      // Text at the top of the 80 dp box, as in Figma.
      textAlignVertical: TextAlignVertical.top,
      cursorColor: GranPalColors.actionPrimary,
      cursorErrorColor: GranPalColors.statusDanger,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        errorText: errorText,
        contentPadding: hasError ? _errorPadding : _padding,
        // Figma error icon (Material "error"), in a 48 dp touch-size slot at
        // the right edge. The message itself is read out by screen readers.
        suffixIcon: hasError
            ? const ExcludeSemantics(
                child: Icon(
                  Icons.error,
                  color: GranPalColors.statusDanger,
                  size: GranPalSizes.icon,
                ),
              )
            : null,
      ),
    );
  }
}

/// The five Figma Text Field states, as in component set 49:732.
@Preview(
  name: 'Text Field · all states',
  group: 'Molecules',
  size: Size(412, 917),
)
Widget granPalTextFieldPreview() {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: GranPalTheme.light(),
    home: Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
        children: [
          const GranPalTextField(
            label: 'Medication name',
            hint: 'Enter medication name',
          ),
          const SizedBox(height: GranPalSpacing.formFieldGap),
          GranPalTextField(
            label: 'Medication name',
            controller: TextEditingController(text: 'Vitamin D'),
            autofocus: true,
          ),
          const SizedBox(height: GranPalSpacing.formFieldGap),
          GranPalTextField(
            label: 'Medication name',
            controller: TextEditingController(text: 'Vitamin D'),
          ),
          const SizedBox(height: GranPalSpacing.formFieldGap),
          const GranPalTextField(
            label: 'Medication name',
            errorText: 'Enter a medication name',
          ),
          const SizedBox(height: GranPalSpacing.formFieldGap),
          GranPalTextField(
            label: 'Medication name',
            controller: TextEditingController(text: 'Vitamin D'),
            enabled: false,
          ),
        ],
      ),
    ),
  );
}
