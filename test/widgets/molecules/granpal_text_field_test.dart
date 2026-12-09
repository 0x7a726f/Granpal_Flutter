import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/theme/theme.dart';
import 'package:granpal/widgets/molecules/granpal_text_field.dart';
import 'package:material_ui/material_ui.dart';

/// Puts [child] at the top of a 364 dp wide column, like a Figma form.
Future<void> pumpInForm(WidgetTester tester, Widget child) {
  return tester.pumpWidget(
    MaterialApp(
      theme: GranPalTheme.light(),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.only(top: 40),
            child: SizedBox(width: 364, child: child),
          ),
        ),
      ),
    ),
  );
}

Finder get fieldFinder => find.byType(GranPalTextField);

InputDecorator decorator(WidgetTester tester) =>
    tester.widget<InputDecorator>(find.byType(InputDecorator));

/// Outline the field is drawing right now.
OutlineInputBorder currentBorder(WidgetTester tester) {
  final InputDecorator d = decorator(tester);
  final InputDecoration dec = d.decoration;
  final InputBorder? border = !dec.enabled
      ? dec.disabledBorder
      : dec.errorText != null
      ? (d.isFocused ? dec.focusedErrorBorder : dec.errorBorder)
      : (d.isFocused ? dec.focusedBorder : dec.enabledBorder);
  return border! as OutlineInputBorder;
}

TextStyle inputStyle(WidgetTester tester) =>
    tester.widget<EditableText>(find.byType(EditableText)).style;

void main() {
  testWidgets('Empty: 80 dp box, label on the outline and the hint', (
    tester,
  ) async {
    await pumpInForm(
      tester,
      const GranPalTextField(
        label: 'Medication name',
        hint: 'Enter medication name',
      ),
    );
    expect(tester.getSize(fieldFinder), const Size(364, 80));
    expect(find.text('Medication name'), findsOneWidget);
    expect(find.text('Enter medication name'), findsOneWidget);
    expect(currentBorder(tester).borderSide.color, GranPalColors.borderDefault);
    expect(currentBorder(tester).borderSide.width, 1);
  });

  testWidgets('text sits 16 dp from the left and top, like Figma', (
    tester,
  ) async {
    await pumpInForm(
      tester,
      GranPalTextField(
        label: 'Medication name',
        controller: TextEditingController(text: 'Vitamin D'),
      ),
    );
    final Offset field = tester.getTopLeft(fieldFinder);
    final Offset text = tester.getTopLeft(find.byType(EditableText));
    expect(text - field, const Offset(16, 16));
    expect(tester.getSize(find.byType(EditableText)).height, 24);
  });

  testWidgets('label is drawn at Caption size and starts at 16 dp', (
    tester,
  ) async {
    await pumpInForm(tester, const GranPalTextField(label: 'Medication name'));
    final Rect label = tester.getRect(find.text('Medication name'));
    final Rect field = tester.getRect(fieldFinder);
    // Caption 14: Material draws a floating label with a line box as tall
    // as the font (14 dp), centred on the top outline like Figma's label.
    expect(label.height, closeTo(14, 0.6));
    expect(label.left - field.left, closeTo(16, 0.01));
    expect(label.center.dy - field.top, closeTo(0, 1.5));
  });

  testWidgets('Focused: 2 dp action/primary outline, label stays brown', (
    tester,
  ) async {
    await pumpInForm(tester, const GranPalTextField(label: 'Medication name'));
    await tester.tap(fieldFinder);
    await tester.pumpAndSettle();
    expect(decorator(tester).isFocused, isTrue);
    expect(currentBorder(tester).borderSide.color, GranPalColors.actionPrimary);
    expect(currentBorder(tester).borderSide.width, 2);
    final RichText label = tester.widget<RichText>(
      find.descendant(
        of: find.text('Medication name'),
        matching: find.byType(RichText),
      ),
    );
    expect(label.text.style!.color, GranPalColors.textSecondary);
  });

  testWidgets('Filled: typing updates the text and calls onChanged', (
    tester,
  ) async {
    final TextEditingController controller = TextEditingController();
    String? changed;
    await pumpInForm(
      tester,
      GranPalTextField(
        label: 'Medication name',
        controller: controller,
        onChanged: (value) => changed = value,
      ),
    );
    await tester.enterText(fieldFinder, 'Calcium');
    expect(controller.text, 'Calcium');
    expect(changed, 'Calcium');
    expect(inputStyle(tester).color, GranPalColors.textPrimary);
    expect(inputStyle(tester).fontSize, 16);
  });

  testWidgets('Error: red outline and label, icon, message, 92 dp in total', (
    tester,
  ) async {
    await pumpInForm(
      tester,
      const GranPalTextField(
        label: 'Medication name',
        errorText: 'Enter a medication name',
      ),
    );
    // Let the message finish its short slide-in animation.
    await tester.pumpAndSettle();
    expect(tester.getSize(fieldFinder), const Size(364, 92));
    expect(find.text('Enter a medication name'), findsOneWidget);
    expect(find.byIcon(Icons.error), findsOneWidget);
    expect(currentBorder(tester).borderSide.color, GranPalColors.statusDanger);
    expect(currentBorder(tester).borderSide.width, 1);

    // The message starts at the field's left edge, 8 dp under the 56 dp box.
    final Rect field = tester.getRect(fieldFinder);
    final Rect message = tester.getRect(find.text('Enter a medication name'));
    expect(message.left, field.left);
    expect(message.top - field.top, 64);

    final RichText label = tester.widget<RichText>(
      find.descendant(
        of: find.text('Medication name'),
        matching: find.byType(RichText),
      ),
    );
    expect(label.text.style!.color, GranPalColors.statusDanger);

    // Error icon: a 48 dp slot flush with the right edge, with the 24 dp
    // glyph centred in it (12 dp from the edge), as in Figma.
    final Rect slot = tester.getRect(find.byIcon(Icons.error));
    expect(slot.size, const Size(48, 48));
    expect(slot.right, field.right);
    final Rect glyph = tester.getRect(
      find.descendant(
        of: find.byIcon(Icons.error),
        matching: find.byType(RichText),
      ),
    );
    expect(glyph.width, closeTo(24, 0.01));
    expect(field.right - glyph.right, closeTo(12, 0.01));
  });

  testWidgets('Error: a long message wraps and stays fully visible', (
    tester,
  ) async {
    const String longMessage =
        'Enter the medication name exactly as it is written on the box, '
        'for example Vitamin D or Calcium';
    await pumpInForm(
      tester,
      const GranPalTextField(label: 'Medication name', errorText: longMessage),
    );
    final Text message = tester.widget<Text>(find.text(longMessage));
    expect(message.maxLines, greaterThanOrEqualTo(2));
    expect(tester.getSize(find.text(longMessage)).height, greaterThan(20));
  });

  testWidgets('Disabled: pale outline and text, cannot be edited', (
    tester,
  ) async {
    final TextEditingController controller = TextEditingController(
      text: 'Vitamin D',
    );
    await pumpInForm(
      tester,
      GranPalTextField(
        label: 'Medication name',
        controller: controller,
        enabled: false,
      ),
    );
    expect(currentBorder(tester).borderSide.color, GranPalColors.borderSubtle);
    expect(inputStyle(tester).color, GranPalColors.disabledText);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).readOnly,
      isTrue,
    );

    await tester.tap(fieldFinder, warnIfMissed: false);
    await tester.pump();
    expect(decorator(tester).isFocused, isFalse);
    expect(controller.text, 'Vitamin D');
  });

  testWidgets('field background is white (bg/surface) in every state', (
    tester,
  ) async {
    await pumpInForm(
      tester,
      const GranPalTextField(label: 'Medication name', enabled: false),
    );
    expect(decorator(tester).decoration.fillColor, GranPalColors.bgSurface);
    expect(decorator(tester).decoration.filled, isTrue);
  });
}
