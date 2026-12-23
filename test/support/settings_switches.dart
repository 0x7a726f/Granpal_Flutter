import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/widgets/molecules/granpal_toggle_row.dart';
import 'package:material_ui/material_ui.dart';

Finder settingsSwitch(String title) => find.descendant(
  of: find.widgetWithText(GranPalToggleRow, title),
  matching: find.byType(Switch),
);

Future<void> tapSettingsSwitch(WidgetTester tester, String title) async {
  await tester.tap(settingsSwitch(title));
  await tester.pumpAndSettle();
}
