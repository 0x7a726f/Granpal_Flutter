import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/data.dart';
import 'package:granpal/main.dart';
import 'package:granpal/widgets/templates/granpal_screen_fit.dart';
import 'package:material_ui/material_ui.dart';

/// A phone of [size] dp with a status bar and Android's three buttons.
void _usePhone(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  const bars = FakeViewPadding(top: 32, bottom: 48);
  tester.view.padding = bars;
  tester.view.viewPadding = bars;
  addTearDown(tester.view.reset);
}

Future<void> _launch(WidgetTester tester, AppRole role) async {
  final now = DateTime(2026, 12, 23, 10);
  final database = InMemoryGranPalDatabase();
  await database.initialize(referenceTime: now);
  await database.saveSettings(AppSettings(selectedRole: role));
  await tester.pumpWidget(GranPalApp(database: database, clock: () => now));
  await tester.pumpAndSettle();
}

void main() {
  // The real font: Flutter's test font is much wider, so less would fit.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final inter = FontLoader('Inter');
    for (final weight in ['Regular', 'SemiBold', 'Bold']) {
      inter.addFont(rootBundle.load('assets/fonts/inter/Inter-$weight.ttf'));
    }
    await inter.load();
  });

  test('scales only phones smaller than the Figma frame, down to 80 %', () {
    double scale(Size size, {double text = 1}) => GranPalScreenFit.scaleFor(
      MediaQueryData(
        size: size,
        textScaler: TextScaler.linear(text),
        viewPadding: const EdgeInsets.only(top: 24, bottom: 24),
      ),
    );
    expect(scale(const Size(412, 917)), 1);
    expect(scale(const Size(480, 1000)), 1);
    expect(scale(const Size(384, 1000)), closeTo(0.932, 0.001));
    expect(scale(const Size(360, 780)), closeTo(0.842, 0.001));
    expect(scale(const Size(320, 480)), 0.8);
    // Landscape, and people who chose very large text.
    expect(scale(const Size(780, 360)), 1);
    expect(scale(const Size(360, 780), text: 1.5), 1);
  });

  testWidgets('a 360 × 780 phone shows every button of the home screens', (
    tester,
  ) async {
    _usePhone(tester, const Size(360, 780));
    const bottom = 780.0 - 48;

    await _launch(tester, AppRole.elder);
    for (final label in ['Open reminder', 'Call family', 'Voice assistant']) {
      expect(find.text(label).hitTestable(), findsOneWidget, reason: label);
      expect(tester.getRect(find.text(label)).bottom, lessThan(bottom));
    }

    await tester.pumpWidget(const SizedBox());
    await _launch(tester, AppRole.caregiver);
    for (final label in ['View alerts', 'Call Grandpa']) {
      expect(find.text(label).hitTestable(), findsOneWidget, reason: label);
    }
    await tester.tap(find.text('Medications').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Add medication').hitTestable(), findsOneWidget);
  });

  testWidgets('opening the keyboard on a small phone keeps the scale', (
    tester,
  ) async {
    _usePhone(tester, const Size(360, 780));
    await _launch(tester, AppRole.caregiver);
    await tester.tap(find.text('Medications').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add medication').hitTestable());
    await tester.pumpAndSettle();

    final field = find.byType(TextField).first;
    final width = tester.getRect(field).width;
    await tester.tap(field);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    await tester.enterText(field, 'Aspirin');
    await tester.pumpAndSettle();

    expect(tester.getRect(field).width, width);
    expect(tester.testTextInput.isVisible, isTrue);
    expect(find.text('Aspirin'), findsOneWidget);
  });

  // Flutter's own check of Android's advice: touch areas of 48 × 48 dp.
  for (final size in const [Size(412, 917), Size(360, 780), Size(320, 640)]) {
    testWidgets('every button is at least 48 dp on ${size.width} dp', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      _usePhone(tester, size);

      Future<void> check(String screen) async {
        final result = await androidTapTargetGuideline.evaluate(tester);
        expect(result.passed, isTrue, reason: '$screen: ${result.reason}');
      }

      Future<void> open(String label) async {
        // The smallest phone scrolls, and a list builds only what is near.
        if (find.text(label).evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            find.text(label),
            100,
            scrollable: find.byType(Scrollable).hitTestable().first,
          );
        }
        await tester.ensureVisible(find.text(label).first);
        await tester.pumpAndSettle();
        await tester.tap(find.text(label).hitTestable().first);
        await tester.pumpAndSettle();
        await check(label);
      }

      Future<void> back() async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }

      await _launch(tester, AppRole.elder);
      await check('Grandpa’s home');
      await open('Open reminder');
      await back();
      await open('Voice assistant');
      await open('Send SOS');
      await back();
      await back();
      await tester.longPress(find.text('GranPal'));
      await tester.pumpAndSettle();
      await check('Demo Controls');
      await open('Trigger fall');
      await open('I need help');
      await open('Call 112 (simulation)');

      await tester.pumpWidget(const SizedBox());
      await _launch(tester, AppRole.caregiver);
      await check('Maria’s home');
      await open('View alerts');
      await back();
      await open('Location');
      await open('Medications');
      await open('Move Vitamin D to 14:30?');
      await open('Keep 14:00');
      await open('Add medication');
      await open('Reminder time');
      await back();
      await back();
      await open('More');
      for (final page in ['Grandpa’s settings', 'Notifications']) {
        await open(page);
        await back();
      }
      await open('Connected people');
      await open('Invite caregiver');
      semantics.dispose();
    });
  }

  // The check above sees a whole settings row as one item, so the switch,
  // the only part that reacts, is measured here.
  for (final size in const [Size(412, 917), Size(360, 780), Size(320, 640)]) {
    testWidgets('settings switches are 48 dp to touch on ${size.width} dp', (
      tester,
    ) async {
      _usePhone(tester, size);
      await _launch(tester, AppRole.caregiver);
      await tester.tap(find.text('More').hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Grandpa’s settings').hitTestable());
      await tester.pumpAndSettle();

      final first = find.byType(Switch).first;
      final area = tester.getRect(first);
      expect(area.width, greaterThanOrEqualTo(47.99));
      expect(area.height, greaterThanOrEqualTo(47.99));

      // The top edge of that area reacts too.
      final before = tester.widget<Switch>(first).value;
      await tester.tapAt(area.topCenter + const Offset(0, 1));
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(first).value, !before);
    });
  }

  testWidgets('a page that fits cannot be dragged', (tester) async {
    _usePhone(tester, const Size(412, 960));
    await _launch(tester, AppRole.elder);
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Good morning!')),
    );
    await gesture.moveBy(const Offset(0, -40));
    await gesture.moveBy(const Offset(0, -40));
    await tester.pump();
    final page = tester.state<ScrollableState>(find.byType(Scrollable).first);
    expect(page.position.isScrollingNotifier.value, isFalse);
    await gesture.up();
  });
}
