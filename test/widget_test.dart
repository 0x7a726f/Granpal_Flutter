import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/main.dart';

void main() {
  testWidgets('GranPal starter screen renders title', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const GranPalApp());

    expect(find.text('GranPal · Phase 3'), findsOneWidget);
  });
}
