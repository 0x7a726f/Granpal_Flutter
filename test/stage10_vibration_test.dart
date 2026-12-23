import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/data.dart';
import 'package:granpal/main.dart';
import 'package:granpal/services/vibration.dart';
import 'package:granpal/widgets/atoms/sos_hold_button.dart';
import 'package:material_ui/material_ui.dart';

import 'support/settings_switches.dart';

class _FakeVibrationEngine implements VibrationEngine {
  final List<String> patterns = [];
  int cancelCount = 0;
  VibrationEngine? _previous;

  void install() {
    _previous = GranPalVibration.engine;
    GranPalVibration.engine = this;
  }

  @override
  Future<bool> vibrate(VibrationPattern pattern) async {
    patterns.add(pattern.name);
    return true;
  }

  @override
  Future<void> cancel() async {
    cancelCount++;
  }

  void clear() {
    patterns.clear();
    cancelCount = 0;
  }

  void uninstall() {
    final previous = _previous;
    if (previous != null) GranPalVibration.engine = previous;
    GranPalVibration.resetForTest();
  }
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).hitTestable());
  await tester.pumpAndSettle();
}

Future<void> _chooseDemoAction(WidgetTester tester, String label) async {
  await tester.longPress(find.text('GranPal'));
  await tester.pumpAndSettle();
  await _tap(tester, label);
}

void main() {
  tearDown(GranPalVibration.resetForTest);

  group('GranPalVibration service wrapper (Stage 10)', () {
    test(
      'returns false and does not throw when no native handler exists',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        expect(
          await GranPalVibration.vibrate(VibrationPattern.fallCheck),
          isFalse,
        );
        await expectLater(GranPalVibration.cancel(), completes);
      },
    );

    test(
      'uses distinct pattern names and respects owner-scoped cancel',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        final fake = _FakeVibrationEngine()..install();
        addTearDown(fake.uninstall);

        final patternNames = VibrationPattern.values.map((p) => p.name).toSet();
        expect(patternNames, hasLength(4));

        final firstOwner = Object();
        final secondOwner = Object();

        expect(
          await GranPalVibration.vibrate(
            VibrationPattern.fallCheck,
            owner: firstOwner,
          ),
          isTrue,
        );
        expect(
          await GranPalVibration.vibrate(
            VibrationPattern.fallCheckUrgent,
            owner: secondOwner,
          ),
          isTrue,
        );

        // Older owner cancelling must not stop the newer owner's vibration.
        await GranPalVibration.cancel(owner: firstOwner);
        expect(fake.cancelCount, 0);

        // Active owner cancelling stops it.
        await GranPalVibration.cancel(owner: secondOwner);
        expect(fake.cancelCount, 1);
        expect(fake.patterns, [
          VibrationPattern.fallCheck.name,
          VibrationPattern.fallCheckUrgent.name,
        ]);
      },
    );
  });

  group('E2 fall check and urgent countdown vibration (Stage 10)', () {
    testWidgets(
      'plays fallCheck on open, switches to stronger fallCheckUrgent at 5 seconds left, and cancels on reply',
      (tester) async {
        final fake = _FakeVibrationEngine()..install();
        addTearDown(fake.uninstall);
        await tester.binding.setSurfaceSize(const Size(412, 917));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final now = DateTime(2026, 12, 10, 14, 5);
        final db = InMemoryGranPalDatabase();
        await db.initialize(referenceTime: now);
        await db.saveSettings(
          const AppSettings(
            selectedRole: AppRole.elder,
            vibrationEnabled: true,
          ),
        );
        await tester.pumpWidget(GranPalApp(database: db, clock: () => now));
        await tester.pumpAndSettle();

        await _chooseDemoAction(tester, 'Trigger fall');
        expect(fake.patterns, [VibrationPattern.fallCheck.name]);

        // After 14 seconds (6 seconds left), countdown is still normal (not urgent).
        await tester.pump(const Duration(seconds: 14));
        expect(find.text('6 seconds left'), findsOneWidget);
        expect(fake.patterns, [VibrationPattern.fallCheck.name]);

        // At 5 seconds left (countdown turns red), plays stronger urgent pattern once.
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('5 seconds left'), findsOneWidget);
        expect(fake.patterns, [
          VibrationPattern.fallCheck.name,
          VibrationPattern.fallCheckUrgent.name,
        ]);

        // Subsequent seconds do not re-trigger urgent pattern.
        await tester.pump(const Duration(seconds: 2));
        expect(find.text('3 seconds left'), findsOneWidget);
        expect(fake.patterns, hasLength(2));

        // Responding cancels vibration immediately.
        await _tap(tester, 'I’m OK');
        expect(fake.cancelCount, greaterThanOrEqualTo(1));
      },
    );

    testWidgets('E2 stays still when C8 vibration is off', (tester) async {
      final fake = _FakeVibrationEngine()..install();
      addTearDown(fake.uninstall);
      await tester.binding.setSurfaceSize(const Size(412, 917));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final now = DateTime(2026, 12, 10, 14, 5);
      final db = InMemoryGranPalDatabase();
      await db.initialize(referenceTime: now);
      await db.saveSettings(
        const AppSettings(selectedRole: AppRole.elder, vibrationEnabled: false),
      );
      await tester.pumpWidget(GranPalApp(database: db, clock: () => now));
      await tester.pumpAndSettle();

      await _chooseDemoAction(tester, 'Trigger fall');
      await tester.pump(const Duration(seconds: 15));
      expect(find.text('5 seconds left'), findsOneWidget);
      expect(fake.patterns, isEmpty);

      await _tap(tester, 'I’m OK');
      expect(fake.patterns, isEmpty);
    });
  });

  group('E4 reminder and E1 SOS hold vibration respect C8 (Stage 10)', () {
    testWidgets(
      'E4 plays medicationReminder when C8 vibration is on and stays still when turned off in C8',
      (tester) async {
        final fake = _FakeVibrationEngine()..install();
        addTearDown(fake.uninstall);
        await tester.binding.setSurfaceSize(const Size(412, 917));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final now = DateTime(2026, 12, 10, 14, 5);
        final db = InMemoryGranPalDatabase();
        await db.initialize(referenceTime: now);
        await db.saveSettings(
          const AppSettings(
            selectedRole: AppRole.elder,
            vibrationEnabled: true,
          ),
        );
        await tester.pumpWidget(GranPalApp(database: db, clock: () => now));
        await tester.pumpAndSettle();

        await _tap(tester, 'Open reminder');
        expect(fake.patterns, [VibrationPattern.medicationReminder.name]);

        await _tap(tester, 'Remind me later');
        expect(fake.cancelCount, greaterThanOrEqualTo(1));

        // Switch to caregiver, disable Vibration in C8, save, switch back.
        await _chooseDemoAction(tester, 'Switch role (keep data)');
        await _tap(tester, AppRole.caregiver.label);
        await tester.tap(find.widgetWithText(NavigationDestination, 'More'));
        await tester.pumpAndSettle();
        await _tap(tester, 'Grandpa’s settings');
        await tapSettingsSwitch(tester, 'Vibration');
        await _tap(tester, 'Save changes');
        await tester.tap(find.widgetWithText(NavigationDestination, 'Home'));
        await tester.pumpAndSettle();
        await _chooseDemoAction(tester, 'Switch role (keep data)');
        await _tap(tester, AppRole.elder.label);

        fake.clear();
        await _tap(tester, 'Open reminder');
        expect(fake.patterns, isEmpty);
      },
    );

    testWidgets(
      'E1 SOS hold plays sosHold, cancels on early release, and respects C8 vibration off',
      (tester) async {
        final fake = _FakeVibrationEngine()..install();
        addTearDown(fake.uninstall);
        await tester.binding.setSurfaceSize(const Size(412, 917));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final now = DateTime(2026, 12, 10, 14, 5);
        final db = InMemoryGranPalDatabase();
        await db.initialize(referenceTime: now);
        await db.saveSettings(
          const AppSettings(
            selectedRole: AppRole.elder,
            vibrationEnabled: true,
          ),
        );
        await tester.pumpWidget(GranPalApp(database: db, clock: () => now));
        await tester.pumpAndSettle();

        final sosCenter = tester.getCenter(find.byType(SosHoldButton));
        final gesture = await tester.startGesture(sosCenter);
        await tester.pump(const Duration(milliseconds: 400));
        expect(fake.patterns, [VibrationPattern.sosHold.name]);

        // Releasing early cancels the SOS hold vibration.
        await gesture.up();
        await tester.pumpAndSettle();
        expect(fake.cancelCount, greaterThanOrEqualTo(1));

        // With C8 Vibration off, holding SOS triggers no vibration.
        fake.clear();
        await db.saveSettings(
          const AppSettings(
            selectedRole: AppRole.elder,
            vibrationEnabled: false,
          ),
        );
        await tester.pumpWidget(
          GranPalApp(key: UniqueKey(), database: db, clock: () => now),
        );
        await tester.pumpAndSettle();

        final sosOffCenter = tester.getCenter(find.byType(SosHoldButton));
        final silentGesture = await tester.startGesture(sosOffCenter);
        await tester.pump(const Duration(milliseconds: 400));
        await silentGesture.up();
        await tester.pumpAndSettle();
        expect(fake.patterns, isEmpty);
      },
    );
  });
}
