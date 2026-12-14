import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/theme/theme.dart';
import 'package:granpal/widgets/molecules/reminder_time_field.dart';
import 'package:granpal/widgets/organisms/caregiver_bottom_navigation.dart';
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
}
