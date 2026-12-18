import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/data.dart';
import 'package:granpal/screens/caregiver/caregiver_invitations.dart';
import 'package:granpal/theme/theme.dart';
import 'package:granpal/widgets/molecules/reminder_time_field.dart';
import 'package:granpal/widgets/organisms/add_medication_form.dart';
import 'package:granpal/widgets/organisms/caregiver_bottom_navigation.dart';
import 'package:granpal/widgets/organisms/granpal_top_app_bar.dart';
import 'package:granpal/widgets/organisms/medication_list.dart';
import 'package:granpal/widgets/templates/granpal_actions_layout.dart';
import 'package:material_ui/material_ui.dart';

/// Android's largest font size (Settings → Display → Font size) on the
/// Medium Phone emulator (1080 × 2340 px, 411 dp wide). These tests load the
/// real Inter font, because line breaks depend on the glyph widths; they sit
/// in their own file so the other tests keep Flutter's test font.
Future<void> _loadInter() async {
  final inter = FontLoader('Inter')
    ..addFont(rootBundle.load('assets/fonts/inter/Inter-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/inter/Inter-SemiBold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/inter/Inter-Bold.ttf'));
  await inter.load();
}

void _useLargestFontOnTestPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.625;
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  setUpAll(_loadInter);

  testWidgets('tab labels grow but stay on one line with the largest font', (
    tester,
  ) async {
    _useLargestFontOnTestPhone(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: GranPalTheme.light(),
        home: const Scaffold(
          bottomNavigationBar: CaregiverBottomNavigation(
            selectedDestination: CaregiverDestination.medications,
          ),
        ),
      ),
    );

    double height(String label) => tester.getSize(find.text(label)).height;
    // "Medications" used to break into "Medication" + "s" at Flutter's own
    // 130 % limit. Now every label has the height of one line.
    for (final destination in CaregiverDestination.values) {
      expect(height(destination.label), height('Home'));
    }
    // The labels still grow with the phone's font size.
    final scale = MediaQuery.textScalerOf(
      tester.element(find.text('Medications')),
    ).scale(1);
    expect(scale, greaterThan(1.1));
    expect(scale, lessThanOrEqualTo(1.3));
  });

  testWidgets('the time picker keeps its OK button with the largest font', (
    tester,
  ) async {
    _useLargestFontOnTestPhone(tester);
    TimeOfDay? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: GranPalTheme.light(),
        home: Scaffold(
          body: ReminderTimeField(
            value: const TimeOfDay(hour: 14, minute: 0),
            onChanged: (time) => picked = time,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Reminder time'));
    await tester.pumpAndSettle();

    // Before the fix the dialog overflowed and OK was cut off.
    final dialog = find.byType(TimePickerDialog);
    expect(
      MediaQuery.textScalerOf(
        tester.element(find.descendant(of: dialog, matching: find.text('OK'))),
      ).scale(1),
      ReminderTimeField.maxTextScale,
    );
    expect(find.text('OK').hitTestable(), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(picked, const TimeOfDay(hour: 14, minute: 0));
  });

  testWidgets(
    'C4 AddMedicationForm scrolls Save medication at 200% font and keeps keyboard focus',
    (tester) async {
      _useLargestFontOnTestPhone(tester);
      MedicationDraft? saved;
      await tester.pumpWidget(
        MaterialApp(
          theme: GranPalTheme.light(),
          home: Scaffold(
            appBar: const GranPalTopAppBar.subpage(title: 'Add medication'),
            body: AddMedicationForm(onSave: (draft) => saved = draft),
          ),
        ),
      );

      expect(find.byType(GranPalActionsLayout), findsOneWidget);
      // At 200% font Save medication scrolls inside the CustomScrollView.
      expect(
        find.ancestor(
          of: find.text('Save medication'),
          matching: find.byType(CustomScrollView),
        ),
        findsOneWidget,
      );

      // Opening the keyboard does not rebuild or drop focus while typing.
      await tester.tap(find.byType(TextField).first);
      await tester.pump();
      EditableText nameField() =>
          tester.widget<EditableText>(find.byType(EditableText).first);
      expect(nameField().focusNode.hasFocus, isTrue);

      tester.view.viewInsets = FakeViewPadding(
        bottom: 300 * tester.view.devicePixelRatio,
      );
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(nameField().focusNode.hasFocus, isTrue);

      tester.testTextInput.enterText('Magnesium');
      await tester.pump();
      expect(find.text('Magnesium'), findsOneWidget);

      // Dismiss keyboard, scroll to Save medication, and submit cleanly.
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      final saveButton = find.widgetWithText(FilledButton, 'Save medication');
      final formScrollable = find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        saveButton,
        150,
        scrollable: formScrollable,
      );
      await tester.pumpAndSettle();
      expect(saveButton.hitTestable(), findsOneWidget);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();
      expect(saved?.name, 'Magnesium');
    },
  );

  testWidgets(
    'C4 keeps Save medication fixed at default scale, preserves saveError semantics, and C3/C4 use GranPalTextStyles.headline',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 917));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: GranPalTheme.light(),
          home: const Scaffold(
            appBar: GranPalTopAppBar.subpage(title: 'Add medication'),
            body: AddMedicationForm(
              onSave: null,
              saveError: 'Could not save medication. Try again.',
            ),
          ),
        ),
      );

      // Heading matches GranPalTextStyles.headline directly.
      expect(
        tester.widget<Text>(find.text('Sample medication')).style,
        GranPalTextStyles.headline,
      );
      // Save medication stays pinned outside the scroll view at default scale.
      expect(
        find.ancestor(
          of: find.text('Save medication'),
          matching: find.byType(CustomScrollView),
        ),
        findsNothing,
      );
      // Disabled button when onSave is null and liveRegion semantics on saveError.
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save medication'),
            )
            .onPressed,
        isNull,
      );
      final errorText = find.text('Could not save medication. Try again.');
      expect(errorText, findsOneWidget);
      expect(
        tester
            .widget<Semantics>(
              find
                  .ancestor(of: errorText, matching: find.byType(Semantics))
                  .first,
            )
            .properties
            .liveRegion,
        isTrue,
      );

      // Opening the keyboard at default scale keeps focus and fixed button.
      await tester.tap(find.byType(TextField).first);
      await tester.pump();
      tester.view.viewInsets = FakeViewPadding(
        bottom: 300 * tester.view.devicePixelRatio,
      );
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).first)
            .focusNode
            .hasFocus,
        isTrue,
      );
      expect(find.text('Save medication').hitTestable(), findsOneWidget);
      tester.view.resetViewInsets();

      // C3 MedicationList heading also uses GranPalTextStyles.headline directly.
      await tester.pumpWidget(
        MaterialApp(
          theme: GranPalTheme.light(),
          home: Scaffold(
            body: MedicationList(
              medications: const [],
              elderName: 'Grandpa',
              onAddMedication: () {},
            ),
          ),
        ),
      );
      expect(
        tester.widget<Text>(find.text('Today’s schedule')).style,
        GranPalTextStyles.headline,
      );
    },
  );

  testWidgets(
    'C7 ConnectedPeopleScreen scrolls Invite caregiver at 200% font and pins it at default scale',
    (tester) async {
      final repository = GranPalRepository(
        InMemoryGranPalDatabase(),
        clock: () => DateTime(2026, 12, 10, 14, 5),
      );
      addTearDown(repository.dispose);
      await repository.initialize();

      // At 200% font on Medium Phone, Invite caregiver scrolls with the page
      // rather than sitting pinned in bottomNavigationBar.
      _useLargestFontOnTestPhone(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: GranPalTheme.light(),
          home: ConnectedPeopleScreen(repository: repository),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).bottomNavigationBar,
        isNull,
      );
      expect(find.byType(GranPalActionsLayout), findsOneWidget);
      expect(
        find.ancestor(
          of: find.text('Invite caregiver'),
          matching: find.byType(CustomScrollView),
        ),
        findsOneWidget,
      );
      final inviteButton = find.widgetWithText(
        FilledButton,
        'Invite caregiver',
      );
      await tester.scrollUntilVisible(inviteButton, 150);
      await tester.pumpAndSettle();
      expect(inviteButton.hitTestable(), findsOneWidget);
      await tester.tap(inviteButton);
      await tester.pumpAndSettle();
      expect(find.text('Create invitation'), findsOneWidget);

      // Return to C7 from C7a, then switch to default scale on 412x917:
      // Invite caregiver stays pinned in bottomNavigationBar so the C7b
      // snackbar appears right above it.
      await tester.pageBack();
      await tester.pumpAndSettle();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      tester.view.reset();
      await tester.binding.setSurfaceSize(const Size(412, 917));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).bottomNavigationBar,
        isNotNull,
      );
      expect(find.text('Invite caregiver').hitTestable(), findsOneWidget);

      // On a short screen (< 600 dp body height) at default scale, it scrolls
      // inside GranPalActionsLayout with no bottomNavigationBar.
      await tester.binding.setSurfaceSize(const Size(412, 550));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).bottomNavigationBar,
        isNull,
      );
      expect(find.byType(GranPalActionsLayout), findsOneWidget);
    },
  );
}
