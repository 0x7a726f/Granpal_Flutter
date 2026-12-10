import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/data.dart';
import 'package:granpal/screens/dev/design_gallery_screen.dart';
import 'package:granpal/theme/theme.dart';
import 'package:granpal/widgets/molecules/granpal_info_card.dart';
import 'package:granpal/widgets/molecules/granpal_select_field.dart';
import 'package:granpal/widgets/molecules/granpal_selection_option.dart';
import 'package:granpal/widgets/molecules/medication_dose_card.dart';
import 'package:granpal/widgets/molecules/medication_frequency_field.dart';
import 'package:granpal/widgets/organisms/caregiver_bottom_navigation.dart';
import 'package:granpal/widgets/organisms/granpal_top_app_bar.dart';
import 'package:granpal/widgets/organisms/medication_list.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('navigation reports the selected caregiver destination', (
    tester,
  ) async {
    CaregiverDestination? selected;
    await tester.pumpWidget(
      MaterialApp(
        theme: GranPalTheme.light(),
        home: Scaffold(
          appBar: const GranPalTopAppBar(title: 'GranPal'),
          bottomNavigationBar: CaregiverBottomNavigation(
            selectedDestination: CaregiverDestination.medications,
            onDestinationSelected: (destination) => selected = destination,
          ),
        ),
      ),
    );

    expect(tester.getTopLeft(find.text('GranPal')).dx, 24);
    expect(tester.getSize(find.byType(GranPalTopAppBar)).height, 65);
    for (final destination in CaregiverDestination.values) {
      expect(find.text(destination.label), findsOneWidget);
    }
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      CaregiverDestination.medications.index,
    );
    await tester.tap(find.text('Location'));
    expect(selected, CaregiverDestination.location);

    // Figma 46:605: the active tab keeps its outline icon, and the bar has
    // no divider line above it.
    final nav = find.byType(CaregiverBottomNavigation);
    expect(tester.getSize(nav).height, 80);
    expect(
      tester
          .widgetList<NavigationDestination>(find.byType(NavigationDestination))
          .map((destination) => destination.selectedIcon),
      everyElement(isNull),
    );
    expect(find.byIcon(Icons.medication_outlined), findsOneWidget);
    expect(find.byIcon(Icons.medication), findsNothing);
    final borders = tester
        .widgetList<DecoratedBox>(
          find.descendant(of: nav, matching: find.byType(DecoratedBox)),
        )
        .map((box) => box.decoration)
        .whereType<BoxDecoration>()
        .where((decoration) => decoration.border != null);
    expect(borders, isEmpty);
  });

  testWidgets('dose cards have distinct treatments for the four statuses', (
    tester,
  ) async {
    final statuses = <MedicationStatus, InfoCardTone>{
      MedicationStatus.confirmed: InfoCardTone.success,
      MedicationStatus.pending: InfoCardTone.warning,
      MedicationStatus.upcoming: InfoCardTone.neutral,
      MedicationStatus.missed: InfoCardTone.danger,
    };
    await tester.pumpWidget(
      MaterialApp(
        theme: GranPalTheme.light(),
        home: Scaffold(
          body: Column(
            children: [
              for (final status in statuses.keys)
                MedicationDoseCard(
                  elderName: 'Grandpa',
                  medication: Medication(
                    id: status.name,
                    elderId: 'grandpa',
                    name: 'Vitamin D',
                    dosage: '1 tablet',
                    scheduledHour: 14,
                    scheduledMinute: 0,
                    todayStatus: status,
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    expect(
      tester
          .widgetList<GranPalInfoCard>(find.byType(GranPalInfoCard))
          .map((card) => card.tone),
      orderedEquals(statuses.values),
    );
    for (final status in statuses.keys) {
      expect(find.text(status.labelFor('Grandpa')), findsOneWidget);
    }
    expect(
      tester
          .widgetList<GranPalInfoCard>(find.byType(GranPalInfoCard))
          .map((card) => card.icon),
      orderedEquals([
        Icons.check_circle_outline,
        Icons.schedule,
        Icons.medication_outlined,
        Icons.error_outline,
      ]),
    );
    // Kept on purpose: the overline stays in normal case (see README).
    expect(find.text('14:00 · Scheduled dose'), findsNWidgets(4));
  });

  testWidgets('open frequency list uses Figma Selection Options', (
    tester,
  ) async {
    MedicationFrequency? chosen;
    await tester.pumpWidget(
      MaterialApp(
        theme: GranPalTheme.light(),
        home: Scaffold(
          body: MedicationFrequencyField(
            value: MedicationFrequency.daily,
            onChanged: (frequency) => chosen = frequency,
          ),
        ),
      ),
    );

    final field = find.byType(GranPalSelectField);
    expect(find.byIcon(Icons.expand_more), findsOneWidget);
    await tester.tap(find.text('Frequency'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.expand_less), findsOneWidget);
    final fieldShape =
        tester
                .widget<Material>(
                  find
                      .descendant(of: field, matching: find.byType(Material))
                      .first,
                )
                .shape!
            as RoundedRectangleBorder;
    expect(fieldShape.side.color, GranPalColors.actionPrimary);
    expect(fieldShape.side.width, 2);

    final options = find.byType(GranPalSelectionOption);
    expect(options, findsNWidgets(2));
    expect(
      tester.getTopLeft(options.first).dy,
      tester.getBottomLeft(field).dy + 8,
    );
    expect(
      tester.getTopLeft(options.last).dy,
      tester.getBottomLeft(options.first).dy,
    );

    Material optionMaterial(String label) => tester.widget<Material>(
      find
          .descendant(
            of: find.widgetWithText(GranPalSelectionOption, label),
            matching: find.byType(Material),
          )
          .first,
    );

    for (final (label, fill, hasCheck) in [
      ('Daily', GranPalColors.stateSelected, true),
      ('Weekly', GranPalColors.bgSurface, false),
    ]) {
      final option = find.widgetWithText(GranPalSelectionOption, label);
      expect(tester.getSize(option), const Size(800, 56));
      final material = optionMaterial(label);
      expect(material.color, fill);
      final shape = material.shape! as RoundedRectangleBorder;
      expect(shape.side, BorderSide.none);
      expect(shape.borderRadius, BorderRadius.circular(12));
      final text = tester.widget<Text>(
        find.descendant(of: option, matching: find.text(label)),
      );
      expect(text.style?.fontWeight, FontWeight.w600);
      expect(text.style?.fontSize, 16);
      expect(text.style?.color, GranPalColors.textPrimary);
      final check = find.descendant(
        of: option,
        matching: find.byIcon(Icons.check),
      );
      expect(check, hasCheck ? findsOneWidget : findsNothing);
      if (hasCheck) {
        expect(tester.widget<Icon>(check).color, GranPalColors.actionPrimary);
      }
      expect(
        tester
            .widget<InkWell>(
              find.descendant(of: option, matching: find.byType(InkWell)),
            )
            .highlightColor,
        GranPalColors.statePressed,
      );
    }

    await tester.tap(find.text('Weekly'));
    await tester.pumpAndSettle();
    expect(chosen, MedicationFrequency.weekly);
    expect(options, findsNothing);
  });

  testWidgets('only one field looks active: frequency list and text field', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: GranPalTheme.light(),
        home: Scaffold(
          body: Column(
            children: [
              const TextField(decoration: InputDecoration(labelText: 'Dose')),
              MedicationFrequencyField(
                value: MedicationFrequency.daily,
                onChanged: (_) {},
              ),
            ],
          ),
        ),
      ),
    );

    EditableText doseText() =>
        tester.widget<EditableText>(find.byType(EditableText));
    final options = find.byType(GranPalSelectionOption);

    // Open list, then tap the dose field: the list closes.
    await tester.tap(find.text('Frequency'));
    await tester.pumpAndSettle();
    expect(options, findsNWidgets(2));
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(doseText().focusNode.hasFocus, isTrue);
    expect(options, findsNothing);
    expect(find.byIcon(Icons.expand_more), findsOneWidget);

    // Dose field focused, then open the list: the dose field loses focus.
    await tester.tap(find.text('Frequency'));
    await tester.pumpAndSettle();
    expect(options, findsNWidgets(2));
    expect(doseText().focusNode.hasFocus, isFalse);

    // Choosing an option still works after the focus changes.
    await tester.tap(find.text('Weekly'));
    await tester.pumpAndSettle();
    expect(options, findsNothing);
  });

  testWidgets('disabled frequency control stays closed and at 45% opacity', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MedicationFrequencyField(
            value: MedicationFrequency.daily,
            onChanged: null,
          ),
        ),
      ),
    );

    final field = find.byType(GranPalSelectField);
    expect(tester.getSize(field).height, 80);
    expect(
      tester
          .widget<Opacity>(
            find.descendant(of: field, matching: find.byType(Opacity)).first,
          )
          .opacity,
      0.45,
    );
    await tester.tap(find.text('Frequency'));
    await tester.pumpAndSettle();
    expect(find.text('Weekly'), findsNothing);
  });

  testWidgets('gallery medication preview validates, edits and adds a sample', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(412, 917));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: GranPalTheme.light(),
        home: const DesignGalleryScreen(),
      ),
    );
    await tester.tap(find.text('Medication preview'));
    await tester.pumpAndSettle();

    expect(find.text('Today’s schedule'), findsOneWidget);
    expect(find.text('Morning medication'), findsOneWidget);
    expect(find.text('Vitamin D'), findsOneWidget);
    expect(find.text('Evening medication'), findsOneWidget);

    final add = find.widgetWithText(OutlinedButton, 'Add medication');
    await tester.scrollUntilVisible(add, 150);
    expect(
      find.descendant(of: add, matching: find.byIcon(Icons.add)),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.widgetWithText(GranPalInfoCard, 'Suggested reminder time'),
        matching: find.byIcon(Icons.history),
      ),
      findsOneWidget,
    );
    await tester.tap(add);
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(find.text('Add medication')).dx, 60);
    expect(tester.getSize(find.byType(BackButton)), const Size(48, 48));
    expect(find.text('Calcium'), findsOneWidget);
    expect(find.text('1 tablet'), findsOneWidget);
    expect(find.text('14:00'), findsOneWidget);
    expect(find.text('Daily'), findsOneWidget);

    final fields = find.byType(TextField);
    final save = find.widgetWithText(FilledButton, 'Save medication');
    await tester.enterText(fields.at(0), '   ');
    await tester.enterText(fields.at(1), '');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Enter a medication name'), findsOneWidget);
    expect(find.text('Enter the prescribed dose'), findsOneWidget);
    expect(find.text('e.g. 1 tablet'), findsOneWidget);

    await tester.enterText(fields.at(0), '  Calcium  ');
    await tester.enterText(fields.at(1), '  2 tablets  ');
    await tester.tap(find.text('Reminder time'));
    await tester.pumpAndSettle();

    final timePicker = find.byType(TimePickerDialog);
    final timeInputs = find.descendant(
      of: timePicker,
      matching: find.byType(TextFormField),
    );
    expect(timeInputs, findsNWidgets(2));
    expect(find.text('PM'), findsNothing);
    await tester.enterText(timeInputs.at(0), '19');
    await tester.enterText(timeInputs.at(1), '45');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('19:45'), findsOneWidget);

    await tester.tap(find.text('Frequency'));
    await tester.pumpAndSettle();
    final openField = find.widgetWithText(GranPalSelectField, 'Frequency');
    expect(tester.widget<GranPalSelectField>(openField).isOpen, isTrue);
    await tester.ensureVisible(find.text('Weekly'));
    await tester.tap(find.text('Weekly'));
    await tester.pumpAndSettle();
    expect(tester.widget<GranPalSelectField>(openField).isOpen, isFalse);
    expect(find.text('Weekly'), findsOneWidget);

    await tester.tap(save);
    await tester.pumpAndSettle();
    final calcium = find.widgetWithText(MedicationDoseCard, 'Calcium');
    expect(calcium, findsOneWidget);
    expect(
      tester.widget<MedicationDoseCard>(calcium).medication.dosage,
      '2 tablets',
    );
    expect(
      tester.widget<MedicationDoseCard>(calcium).medication.frequency,
      MedicationFrequency.weekly,
    );
    expect(find.text('19:45 · Scheduled dose'), findsOneWidget);
    expect(
      tester.getTopLeft(calcium).dy,
      lessThan(tester.getTopLeft(find.text('Evening medication')).dy),
    );

    // The taller dose cards leave the button half under the bottom bar.
    await tester.scrollUntilVisible(add, 150);
    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    await tester.enterText(fields.first, 'Discard this');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    final list = tester.widget<MedicationList>(find.byType(MedicationList));
    expect(list.medications.map((medication) => medication.name), [
      'Morning medication',
      'Vitamin D',
      'Calcium',
      'Evening medication',
    ]);
  });
}
