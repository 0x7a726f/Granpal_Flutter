import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/data.dart';
import 'package:granpal/screens/dev/design_gallery_screen.dart';
import 'package:granpal/theme/theme.dart';
import 'package:granpal/widgets/molecules/granpal_info_card.dart';
import 'package:granpal/widgets/molecules/granpal_select_field.dart';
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

    await tester.scrollUntilVisible(add, 150);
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
