import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/main.dart';
import 'package:granpal/theme/theme.dart';
import 'package:granpal/widgets/atoms/granpal_action_button.dart';
import 'package:granpal/widgets/molecules/granpal_text_field.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('app starts on the design gallery with the GranPal theme', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const GranPalApp());

    expect(find.text('GranPal · Design system'), findsOneWidget);

    final BuildContext context = tester.element(find.byType(Scaffold).first);
    expect(Theme.of(context).colorScheme.primary, GranPalColors.actionPrimary);
    expect(Theme.of(context).scaffoldBackgroundColor, GranPalColors.bgScreen);
    expect(Theme.of(context).textTheme.bodyMedium!.fontFamily, 'Inter');
  });

  testWidgets('gallery: the name check shows and clears the field error', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const GranPalApp());

    final Finder check = find.widgetWithText(
      GranPalActionButton,
      'Check the name',
    );
    // The name field is the first text field in the gallery.
    final Finder nameField = find
        .byType(GranPalTextField, skipOffstage: false)
        .first;
    String? nameError() => tester.widget<GranPalTextField>(nameField).errorText;

    Future<void> tapCheck() async {
      // The page list (a focused text field has its own scrollable too).
      await tester.scrollUntilVisible(
        check,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(check);
      await tester.pumpAndSettle();
      await tester.tap(check);
      await tester.pump();
    }

    // Empty name → error.
    await tapCheck();
    expect(nameError(), 'Enter a medication name');

    // Typing clears the error.
    await tester.ensureVisible(nameField);
    await tester.pumpAndSettle();
    await tester.enterText(nameField, 'Calcium');
    await tester.pump();
    expect(nameError(), isNull);

    // A filled name passes the check.
    await tapCheck();
    expect(nameError(), isNull);
  });
}
