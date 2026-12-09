import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/models/app_role.dart';
import 'package:granpal/main.dart';
import 'package:granpal/theme/theme.dart';
import 'package:granpal/widgets/organisms/medication_list.dart';
import 'package:granpal/widgets/atoms/granpal_action_button.dart';
import 'package:granpal/widgets/molecules/granpal_text_field.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('app starts on role selection with the GranPal theme', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const GranPalApp());
    await tester.pumpAndSettle();

    expect(find.text('Choose your role'), findsOneWidget);
    expect(find.text(AppRole.elder.label), findsOneWidget);
    expect(find.text(AppRole.caregiver.label), findsOneWidget);
    expect(find.text('GranPal · Design system'), findsNothing);

    final BuildContext context = tester.element(find.byType(Scaffold).first);
    expect(Theme.of(context).colorScheme.primary, GranPalColors.actionPrimary);
    expect(Theme.of(context).scaffoldBackgroundColor, GranPalColors.bgScreen);
    expect(Theme.of(context).textTheme.bodyMedium!.fontFamily, 'Inter');
  });

  testWidgets(
    'caregiver saves to the shared schedule and Back discards edits',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 917));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(const GranPalApp());
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppRole.caregiver.label));
      await tester.pumpAndSettle();

      expect(find.text('Grandpa'), findsOneWidget);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      expect(navigator.canPop(), isFalse);
      expect(find.text('Choose your role'), findsNothing);

      await tester.tap(
        find.widgetWithText(NavigationDestination, 'Medications'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Today’s schedule'), findsOneWidget);

      final add = find.widgetWithText(OutlinedButton, 'Add medication');
      final save = find.widgetWithText(FilledButton, 'Save medication');
      final fields = find.byType(TextField);
      Future<void> openForm() async {
        await tester.scrollUntilVisible(add, 150);
        await tester.tap(add);
        await tester.pumpAndSettle();
      }

      await openForm();
      expect(find.text('Calcium'), findsOneWidget);
      expect(find.text('1 tablet'), findsOneWidget);
      expect(find.text('14:00'), findsOneWidget);
      expect(find.text('Daily'), findsOneWidget);

      await tester.enterText(fields.first, ' ');
      await tester.enterText(fields.last, '');
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('Enter a medication name'), findsOneWidget);
      expect(find.text('Enter the prescribed dose'), findsOneWidget);

      await tester.enterText(fields.first, ' Calcium ');
      await tester.enterText(fields.last, '2 tablets');
      await tester.tap(save);
      await tester.pumpAndSettle();

      final list = find.byType(MedicationList);
      final savedSchedule = tester.widget<MedicationList>(list).medications;
      expect(savedSchedule.map((med) => med.scheduledTotalMinutes), [
        8 * 60,
        14 * 60,
        14 * 60,
        20 * 60,
      ]);
      expect(savedSchedule.map((med) => med.name), contains('Calcium'));

      await openForm();
      await tester.enterText(fields.first, 'Unsaved medication');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(tester.widget<MedicationList>(list).medications, hasLength(4));
      expect(find.text('Unsaved medication'), findsNothing);

      await tester.tap(find.widgetWithText(NavigationDestination, 'Home'));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('GranPal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Switch role (keep data)'));
      await tester.pumpAndSettle();
      expect(find.text('Choose your role'), findsOneWidget);

      await tester.tap(find.text(AppRole.caregiver.label));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(NavigationDestination, 'Medications'),
      );
      await tester.pumpAndSettle();
      final medications = tester.widget<MedicationList>(list).medications;
      final calcium = medications.singleWhere((med) => med.name == 'Calcium');
      expect(calcium.dosage, '2 tablets');
      expect(medications, hasLength(4));
    },
  );

  testWidgets('Android Back on a caregiver tab returns to Home first', (
    tester,
  ) async {
    await tester.pumpWidget(const GranPalApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppRole.caregiver.label));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, 'Medications'));
    await tester.pumpAndSettle();
    int selectedTab() =>
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;
    expect(selectedTab(), 2);

    // Simulates the Android system Back button.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(selectedTab(), 0);
    expect(find.text('Today’s schedule'), findsNothing);
    expect(find.text('Grandpa'), findsOneWidget);
  });

  testWidgets('gallery: the name check shows and clears the field error', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const GranPalApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppRole.elder.label));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('GranPal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Design gallery'));
    await tester.pumpAndSettle();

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
