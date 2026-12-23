import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/data.dart';
import 'package:granpal/main.dart';
import 'package:granpal/screens/elder/call_112_simulation_screen.dart';
import 'package:granpal/screens/elder/fall_check_screen.dart';
import 'package:granpal/screens/elder/medication_reminder_screen.dart';
import 'package:granpal/screens/elder/sos_sent_screen.dart';
import 'package:granpal/services/fall_detector.dart';
import 'package:granpal/widgets/atoms/sos_hold_button.dart';
import 'package:granpal/widgets/organisms/granpal_action_dialog.dart';
import 'package:material_ui/material_ui.dart';

class _FakeAccelerometerEngine implements AccelerometerEngine {
  _FakeAccelerometerEngine({this.grantStart = true, this.pendingStart});

  bool grantStart;

  /// When set, start() waits for it, like a slow sensor.
  final Future<bool>? pendingStart;
  int startCount = 0;
  int stopCount = 0;
  int _nextTimestampMs = 1000;
  void Function(AccelerometerSample sample)? _onSample;
  AccelerometerEngine? _previous;

  void install() {
    _previous = FallDetectionService.engine;
    FallDetectionService.engine = this;
  }

  @override
  Future<bool> start(void Function(AccelerometerSample sample) onSample) async {
    startCount++;
    final started = await (pendingStart ?? Future.value(grantStart));
    _onSample = started ? onSample : null;
    return started;
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }

  Future<void> emitSample({
    required double x,
    required double y,
    required double z,
    required int timestampMs,
  }) async {
    _onSample?.call(
      AccelerometerSample(x: x, y: y, z: z, timestampMs: timestampMs),
    );
  }

  Future<void> emitFallSequence({int? startMs}) async {
    final t0 = startMs ?? _nextTimestampMs;
    await emitSample(x: 0.0, y: 0.5, z: 0.0, timestampMs: t0);
    await emitSample(x: 0.0, y: 0.5, z: 0.0, timestampMs: t0 + 120);
    await emitSample(x: 0.0, y: 26.0, z: 0.0, timestampMs: t0 + 150);
    await emitSample(x: 0.0, y: 9.81, z: 0.0, timestampMs: t0 + 200);
    await emitSample(x: 0.0, y: 9.81, z: 0.0, timestampMs: t0 + 900);
    await emitSample(x: 0.0, y: 9.81, z: 0.0, timestampMs: t0 + 1700);
    _nextTimestampMs = t0 + 2000;
  }

  void uninstall() {
    final previous = _previous;
    if (previous != null) FallDetectionService.engine = previous;
    FallDetectionService.resetForTest();
  }
}

final _now = DateTime(2026, 12, 10, 14, 5);

Future<InMemoryGranPalDatabase> _launchApp(
  WidgetTester tester, {
  AppRole? role = AppRole.elder,
}) async {
  await tester.binding.setSurfaceSize(const Size(412, 917));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final db = InMemoryGranPalDatabase();
  await db.initialize(referenceTime: _now);
  if (role != null) {
    await db.saveSettings(AppSettings(selectedRole: role));
  }
  await tester.pumpWidget(GranPalApp(database: db, clock: () => _now));
  await tester.pumpAndSettle();
  return db;
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).hitTestable());
  await tester.pumpAndSettle();
}

Future<void> _holdSos(WidgetTester tester) async {
  final sos = find.byType(SosHoldButton);
  await tester.ensureVisible(sos);
  await tester.pumpAndSettle();
  final hold = await tester.startGesture(tester.getCenter(sos));
  await tester.pump(GranPalDemoConstants.sosHoldDuration);
  await hold.up();
  await tester.pumpAndSettle();
  expect(find.byType(SosSentScreen), findsOneWidget);
}

void _sendLifecycle(WidgetTester tester, List<AppLifecycleState> states) {
  for (final state in states) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

/// Near-weightless readings, ending 20 ms before a hit at [impactMs].
void _fallUntil(FallDetector detector, int impactMs, {int durationMs = 110}) {
  for (final ts in [impactMs - 20 - durationMs, impactMs - 20]) {
    expect(
      detector.addSample(
        AccelerometerSample(x: 0, y: 0.5, z: 0, timestampMs: ts),
      ),
      isFalse,
    );
  }
}

/// Feeds a hit of [impact] m/s² and two seconds of stillness; returns
/// whether that was reported as a fall.
bool _hitThenStill(FallDetector detector, int impactMs, {double impact = 30}) {
  var fell = detector.addSample(
    AccelerometerSample(x: 0, y: impact, z: 0, timestampMs: impactMs),
  );
  for (var ts = impactMs + 50; ts <= impactMs + 2050; ts += 50) {
    fell |= detector.addSample(
      AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: ts),
    );
  }
  return fell;
}

void main() {
  tearDown(() {
    FallDetectionService.resetForTest();
  });

  group('FallDetector pure-Dart state machine (Stage 10)', () {
    test(
      'triggers exactly once on a sharp spike followed by 1.5 s of stillness',
      () {
        final detector = FallDetector();

        // Resting before impact.
        expect(
          detector.addSample(
            const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 1000),
          ),
          isFalse,
        );

        // Sharp impact spike (>= 22 m/s²).
        _fallUntil(detector, 1200);
        expect(
          detector.addSample(
            const AccelerometerSample(x: 16, y: 18, z: 0, timestampMs: 1200),
          ),
          isFalse,
        );

        // Stillness starts at 1300 ms and continues just under 1500 ms.
        expect(
          detector.addSample(
            const AccelerometerSample(x: 0, y: 9.9, z: 0, timestampMs: 1300),
          ),
          isFalse,
        );
        expect(
          detector.addSample(
            const AccelerometerSample(x: 0.4, y: 9.7, z: 0, timestampMs: 2799),
          ),
          isFalse,
        );

        // At 1500 ms of continuous stillness -> fall detected once!
        expect(
          detector.addSample(
            const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 2800),
          ),
          isTrue,
        );

        // Subsequent still samples do not re-trigger.
        expect(
          detector.addSample(
            const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 3000),
          ),
          isFalse,
        );
      },
    );

    test('a hit without falling first is not a fall: putting the phone on a desk, a knock', () {
      for (final impact in [22.0, 30.0, 60.0]) {
        final detector = FallDetector()
          ..addSample(
            const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 0),
          );
        expect(_hitThenStill(detector, 1000, impact: impact), isFalse);
      }
      // Let go of 1–2 cm above the desk: about 60 ms.
      final dropped = FallDetector();
      _fallUntil(dropped, 1000, durationMs: 60);
      expect(_hitThenStill(dropped, 1000), isFalse);
    });

    test('a hit counts only within half a second after falling', () {
      final soon = FallDetector();
      _fallUntil(soon, 1000);
      expect(_hitThenStill(soon, 1400), isTrue);

      final late = FallDetector();
      _fallUntil(late, 1000);
      expect(_hitThenStill(late, 1600), isFalse);
    });

    test('a person falling is not fully weightless and still counts', () {
      final detector = FallDetector();
      for (final (ts, y) in [(700, 9.0), (780, 7.0), (840, 5.5), (960, 4.0)]) {
        detector.addSample(
          AccelerometerSample(x: 0, y: y, z: 0, timestampMs: ts),
        );
      }
      expect(_hitThenStill(detector, 1000), isTrue);
    });

    test('the sensor wrapper passes on every reading of a fall or a hit', () {
      bool important(double y) => PackageAccelerometerEngine.isImportant(
        AccelerometerSample(x: 0, y: y, z: 0, timestampMs: 0),
      );
      expect([0.5, 6.0, 18.0, 40.0].every(important), isTrue);
      expect([7.0, 9.81, 14.0].any(important), isFalse);
    });

    test('partial stillness interrupted by movement resets stillness tracking and expires past post-impact window', () {
      final detector = FallDetector();

      // Impact at t = 1000 ms (postImpactWindowMs = 4500 ms -> expires after 5500 ms).
      _fallUntil(detector, 1000);
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 25.0, z: 0, timestampMs: 1000),
        ),
        isFalse,
      );

      // Partial stillness (1000 ms < 1500 ms), then interrupted by 14.5 m/s² movement.
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 1100),
        ),
        isFalse,
      );
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 2100),
        ),
        isFalse,
      );
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 14.5, z: 0, timestampMs: 2200),
        ),
        isFalse,
      );

      // Another 1000 ms of stillness does NOT accumulate onto the interrupted span.
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 2300),
        ),
        isFalse,
      );
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 3300),
        ),
        isFalse,
      );
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 14.5, z: 0, timestampMs: 3400),
        ),
        isFalse,
      );

      // Keep moving past t = 5500 ms so stillness never begins within the window.
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 14.5, z: 0, timestampMs: 4500),
        ),
        isFalse,
      );
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 14.5, z: 0, timestampMs: 5600),
        ),
        isFalse,
      );

      // Resting still after the window expired stays idle.
      for (var ts = 5700; ts <= 9000; ts += 500) {
        expect(
          detector.addSample(
            AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: ts),
          ),
          isFalse,
        );
      }
    });

    test('stillness starting inside post-impact window completes past 4.5 s, while breaking stillness past 4.5 s resets to idle', () {
      // Case 1: impact at t = 0, movement until t = 3100, stillness 3200..4700 triggers cleanly.
      final triggers = FallDetector();
      _fallUntil(triggers, 0);
      expect(
        triggers.addSample(
          const AccelerometerSample(x: 0, y: 25.0, z: 0, timestampMs: 0),
        ),
        isFalse,
      );
      for (var ts = 500; ts <= 3100; ts += 650) {
        expect(
          triggers.addSample(
            AccelerometerSample(x: 0, y: 14.5, z: 0, timestampMs: ts),
          ),
          isFalse,
        );
      }
      expect(
        triggers.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 3200),
        ),
        isFalse,
      );
      expect(
        triggers.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 4600),
        ),
        isFalse,
      );
      expect(
        triggers.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 4700),
        ),
        isTrue,
      );

      // Case 2: impact at t = 0, stillness 3200..4500, movement breaks stillness at t = 4600 -> resets to idle.
      final resets = FallDetector();
      _fallUntil(resets, 0);
      expect(
        resets.addSample(
          const AccelerometerSample(x: 0, y: 25.0, z: 0, timestampMs: 0),
        ),
        isFalse,
      );
      expect(
        resets.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 3200),
        ),
        isFalse,
      );
      expect(
        resets.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 4500),
        ),
        isFalse,
      );
      expect(
        resets.addSample(
          const AccelerometerSample(x: 0, y: 14.5, z: 0, timestampMs: 4600),
        ),
        isFalse,
      );
      // Subsequent stillness cannot trigger because impact was cleared at t = 4600.
      for (var ts = 4700; ts <= 7000; ts += 500) {
        expect(
          resets.addSample(
            AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: ts),
          ),
          isFalse,
        );
      }
    });

    test(
      'does not trigger on gentle movement or normal walking below threshold',
      () {
        final detector = FallDetector();
        const magnitudes = [
          9.81,
          12.5,
          15.0,
          18.5,
          21.9,
          14.0,
          9.81,
          9.81,
          9.81,
          9.81,
        ];
        var ts = 1000;
        for (final mag in magnitudes) {
          expect(
            detector.addSample(
              AccelerometerSample(x: 0, y: mag, z: 0, timestampMs: ts),
            ),
            isFalse,
          );
          ts += 600;
        }
      },
    );

    test('suppresses back-to-back triggers during 10 s cooldown, then detects a new fall', () {
      final detector = FallDetector();

      // First fall completes at t = 2600 ms -> cooldown until 12600 ms.
      _fallUntil(detector, 1000);
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 24.0, z: 0, timestampMs: 1000),
        ),
        isFalse,
      );
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 1100),
        ),
        isFalse,
      );
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 2600),
        ),
        isTrue,
      );

      // Another impact + stillness inside cooldown is ignored completely.
      _fallUntil(detector, 4000);
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 28.0, z: 0, timestampMs: 4000),
        ),
        isFalse,
      );
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 4100),
        ),
        isFalse,
      );
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 6000),
        ),
        isFalse,
      );
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 28.0, z: 0, timestampMs: 12599),
        ),
        isFalse,
      );

      // At t = 12600 ms cooldown has expired -> a new fall triggers.
      _fallUntil(detector, 12750);
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 25.0, z: 0, timestampMs: 12750),
        ),
        isFalse,
      );
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 12850),
        ),
        isFalse,
      );
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 14350),
        ),
        isTrue,
      );
    });

    test('a fresh spike during the post-impact window refreshes impact time and resets stillness', () {
      final detector = FallDetector();

      // First impact at t = 1000 ms, still for 1000 ms (not enough yet).
      _fallUntil(detector, 1000);
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 24.0, z: 0, timestampMs: 1000),
        ),
        isFalse,
      );
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 1100),
        ),
        isFalse,
      );
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 2100),
        ),
        isFalse,
      );

      // Fresh impact spike at t = 2500 ms resets stillness and extends window to 7000 ms.
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 27.0, z: 0, timestampMs: 2500),
        ),
        isFalse,
      );
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 2600),
        ),
        isFalse,
      );
      // Only 1000 ms since refreshed stillness start -> still false.
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 3600),
        ),
        isFalse,
      );
      // 1500 ms since refreshed stillness start (within refreshed window) -> true!
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 4100),
        ),
        isTrue,
      );
    });

    test('reset clears pending impact, stillness, and cooldown; ignores non-finite and backwards samples', () {
      final detector = FallDetector();

      // Non-finite values are safely ignored.
      expect(
        detector.addSample(
          const AccelerometerSample(
            x: double.nan,
            y: 25.0,
            z: 0,
            timestampMs: 1000,
          ),
        ),
        isFalse,
      );
      expect(
        detector.addSample(
          const AccelerometerSample(
            x: double.infinity,
            y: 0,
            z: 0,
            timestampMs: 1100,
          ),
        ),
        isFalse,
      );

      // Start a fall sequence, then reset before stillness finishes.
      _fallUntil(detector, 2000);
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 26.0, z: 0, timestampMs: 2000),
        ),
        isFalse,
      );
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 2100),
        ),
        isFalse,
      );

      // Backwards timestamp does not corrupt state.
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 1500),
        ),
        isFalse,
      );

      detector.reset();

      // Residual stillness after reset cannot complete the old impact.
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 3700),
        ),
        isFalse,
      );

      // Trigger a fall, enter cooldown, then reset -> immediately ready again.
      _fallUntil(detector, 4000);
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 26.0, z: 0, timestampMs: 4000),
        ),
        isFalse,
      );
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 4100),
        ),
        isFalse,
      );
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 5600),
        ),
        isTrue,
      );

      detector.reset();
      _fallUntil(detector, 6000);
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 26.0, z: 0, timestampMs: 6000),
        ),
        isFalse,
      );
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 6100),
        ),
        isFalse,
      );
      expect(
        detector.addSample(
          const AccelerometerSample(x: 0, y: 9.81, z: 0, timestampMs: 7600),
        ),
        isTrue,
      );
    });
  });

  group('FallDetectionService platform wrapper (Stage 10)', () {
    test(
      'returns false and does not throw when no native handler exists',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        expect(
          await FallDetectionService.start(onFallDetected: () {}),
          isFalse,
        );
        await expectLater(FallDetectionService.stop(), completes);
      },
    );

    test('forwards start/stop, feeds onSample events to detector, and fires onFallDetected', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final fake = _FakeAccelerometerEngine()..install();
      addTearDown(fake.uninstall);

      var detections = 0;
      expect(
        await FallDetectionService.start(onFallDetected: () => detections++),
        isTrue,
      );
      expect(fake.startCount, 1);

      // NaN and infinite readings are ignored safely without throwing.
      await fake.emitSample(x: double.nan, y: 25.0, z: 0, timestampMs: 500);
      await fake.emitSample(
        x: double.infinity,
        y: 26.0,
        z: 0,
        timestampMs: 600,
      );
      expect(detections, 0);

      // Valid fall sequence triggers callback once.
      await fake.emitFallSequence(startMs: 1000);
      expect(detections, 1);

      // resetDetector clears cooldown so a new sequence triggers again.
      FallDetectionService.resetDetector();
      await fake.emitFallSequence(startMs: 3000);
      expect(detections, 2);

      // Stopping unregisters callback and invokes native stop.
      await FallDetectionService.stop();
      expect(fake.stopCount, 1);
      await fake.emitFallSequence(startMs: 20000);
      expect(detections, 2);
    });

    test(
      'start returns false when superseded by stop before platform replies',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        final completer = Completer<bool>();
        final fake = _FakeAccelerometerEngine(pendingStart: completer.future)
          ..install();
        addTearDown(fake.uninstall);

        final startFuture = FallDetectionService.start(onFallDetected: () {});
        await FallDetectionService.stop();
        completer.complete(true);
        expect(await startFuture, isFalse);
      },
    );
  });

  group('Accelerometer fall detection opens E2 from any elder screen (Stage 10)', () {
    testWidgets(
      'opens E2 from E1 and answering I’m OK returns to E1 and logs check',
      (tester) async {
        final fake = _FakeAccelerometerEngine()..install();
        addTearDown(fake.uninstall);

        final db = await _launchApp(tester, role: AppRole.elder);
        expect(fake.startCount, 1);

        await fake.emitFallSequence();
        await tester.pumpAndSettle();
        expect(find.byType(FallCheckScreen), findsOneWidget);
        expect(find.text('Are you okay?'), findsOneWidget);

        await _tap(tester, 'I’m OK');
        expect(find.byType(FallCheckScreen), findsNothing);
        expect(
          find.textContaining(RegExp(r'^Good (morning|afternoon|evening)!$')),
          findsOneWidget,
        );

        final alerts = await db.getAlerts();
        expect(
          alerts.any(
            (alert) =>
                alert.type == AlertType.possibleFallOk &&
                alert.timestamp == _now,
          ),
          isTrue,
        );
      },
    );

    testWidgets(
      'opens E2 from E4; answering I’m OK returns to E4, and answering I need help opens E5',
      (tester) async {
        final fake = _FakeAccelerometerEngine()..install();
        addTearDown(fake.uninstall);

        final db = await _launchApp(tester, role: AppRole.elder);
        await _tap(tester, 'Open reminder');
        expect(find.byType(MedicationReminderScreen), findsOneWidget);

        // First fall on E4 -> I’m OK returns cleanly to E4.
        await fake.emitFallSequence();
        await tester.pumpAndSettle();
        expect(find.byType(FallCheckScreen), findsOneWidget);

        await _tap(tester, 'I’m OK');
        expect(find.byType(FallCheckScreen), findsNothing);
        expect(find.byType(MedicationReminderScreen), findsOneWidget);

        // Second fall on E4 -> I need help opens E5 and removes stale E4 underneath.
        await fake.emitFallSequence();
        await tester.pumpAndSettle();
        expect(find.byType(FallCheckScreen), findsOneWidget);

        await _tap(tester, 'I need help');
        expect(find.byType(FallCheckScreen), findsNothing);
        expect(find.byType(SosSentScreen), findsOneWidget);
        expect(find.text('Help is on the way'), findsOneWidget);

        final activeAlerts = (await db.getAlerts()).where((a) => a.isActive);
        expect(activeAlerts, hasLength(1));
        expect(activeAlerts.single.type, AlertType.helpRequested);

        // Cancelling E5 returns straight to E1 with no stale E4 left underneath.
        await _tap(tester, 'Cancel – I’m fine');
        await _tap(tester, 'Yes, I’m fine');
        expect(find.byType(SosSentScreen), findsNothing);
        expect(find.byType(MedicationReminderScreen), findsNothing);
        expect(
          find.textContaining(RegExp(r'^Good (morning|afternoon|evening)!$')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'opens E2 while E4 voice reply dialog is open: I’m OK returns to dialog, I need help opens E5 and cancel returns to E1',
      (tester) async {
        final fake = _FakeAccelerometerEngine()..install();
        addTearDown(fake.uninstall);

        await _launchApp(tester, role: AppRole.elder);
        await _tap(tester, 'Open reminder');
        await tester.ensureVisible(find.text('Tap to choose a reply'));
        await tester.pumpAndSettle();
        await _tap(tester, 'Tap to choose a reply');

        final voiceDialog = find.byWidgetPredicate(
          (widget) => widget is GranPalVoiceReplyDialog,
        );
        expect(voiceDialog, findsOneWidget);

        // Fall while voice reply dialog is open pushes E2 on top.
        await fake.emitFallSequence();
        await tester.pumpAndSettle();
        expect(find.byType(FallCheckScreen), findsOneWidget);
        expect(find.text('Are you okay?'), findsOneWidget);

        // Answering I’m OK closes E2 and leaves the dialog intact on E4.
        await _tap(tester, 'I’m OK');
        expect(find.byType(FallCheckScreen), findsNothing);
        expect(voiceDialog, findsOneWidget);

        // Second fall -> I need help escalates to E5 and clears dialog + E4 underneath.
        await fake.emitFallSequence();
        await tester.pumpAndSettle();
        expect(find.byType(FallCheckScreen), findsOneWidget);

        await _tap(tester, 'I need help');
        expect(find.byType(FallCheckScreen), findsNothing);
        expect(find.byType(SosSentScreen), findsOneWidget);
        expect(voiceDialog, findsNothing);

        // Cancelling E5 returns straight to E1 (no stale dialog or E4).
        await _tap(tester, 'Cancel – I’m fine');
        await _tap(tester, 'Yes, I’m fine');
        expect(find.byType(SosSentScreen), findsNothing);
        expect(voiceDialog, findsNothing);
        expect(find.byType(MedicationReminderScreen), findsNothing);
        expect(
          find.textContaining(RegExp(r'^Good (morning|afternoon|evening)!$')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'opens E2 while E5 is open: I’m OK returns to E5 and I need help does not push duplicate E5',
      (tester) async {
        final fake = _FakeAccelerometerEngine()..install();
        addTearDown(fake.uninstall);

        final db = await _launchApp(tester, role: AppRole.elder);
        await _holdSos(tester);
        final originalAlert = (await db.getAlerts()).singleWhere(
          (alert) => alert.isActive,
        );

        // Fall while E5 is open -> answering I’m OK returns to E5 cleanly.
        await fake.emitFallSequence();
        await tester.pumpAndSettle();
        expect(find.byType(FallCheckScreen), findsOneWidget);

        await _tap(tester, 'I’m OK');
        expect(find.byType(FallCheckScreen), findsNothing);
        expect(find.byType(SosSentScreen), findsOneWidget);

        // Fall while E5 is open -> answering I need help does NOT duplicate E5.
        await fake.emitFallSequence();
        await tester.pumpAndSettle();
        expect(find.byType(FallCheckScreen), findsOneWidget);

        await _tap(tester, 'I need help');
        expect(find.byType(FallCheckScreen), findsNothing);
        expect(find.byType(SosSentScreen), findsOneWidget);
        expect(
          (await db.getAlerts()).singleWhere((alert) => alert.isActive).id,
          originalAlert.id,
        );

        // A single cancellation returns straight to E1 (proving no duplicate E5).
        await _tap(tester, 'Cancel – I’m fine');
        await _tap(tester, 'Yes, I’m fine');
        expect(find.byType(SosSentScreen), findsNothing);
        expect(
          find.textContaining(RegExp(r'^Good (morning|afternoon|evening)!$')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'escalating on E2 while E5 has Cancel the alert? dialog open dismisses the dialog without duplicating E5',
      (tester) async {
        final fake = _FakeAccelerometerEngine()..install();
        addTearDown(fake.uninstall);

        final db = await _launchApp(tester, role: AppRole.elder);
        await _holdSos(tester);
        final originalAlert = (await db.getAlerts()).singleWhere(
          (alert) => alert.isActive,
        );

        // Open Cancel the alert? dialog on E5, then escalate via I need help.
        await _tap(tester, 'Cancel – I’m fine');
        expect(find.text('Cancel the alert?'), findsOneWidget);

        await fake.emitFallSequence();
        await tester.pumpAndSettle();
        expect(find.byType(FallCheckScreen), findsOneWidget);

        await _tap(tester, 'I need help');
        expect(find.byType(FallCheckScreen), findsNothing);
        expect(find.text('Cancel the alert?'), findsNothing);
        expect(find.byType(SosSentScreen), findsOneWidget);
        expect(
          (await db.getAlerts()).singleWhere((alert) => alert.isActive).id,
          originalAlert.id,
        );

        // Open Cancel the alert? dialog again, then let E2's 20 s countdown time out.
        await _tap(tester, 'Cancel – I’m fine');
        expect(find.text('Cancel the alert?'), findsOneWidget);

        await fake.emitFallSequence();
        await tester.pumpAndSettle();
        expect(find.byType(FallCheckScreen), findsOneWidget);

        await tester.pump(GranPalDemoConstants.fallCheckCountdown);
        await tester.pumpAndSettle();
        expect(find.byType(FallCheckScreen), findsNothing);
        expect(find.text('Cancel the alert?'), findsNothing);
        expect(find.byType(SosSentScreen), findsOneWidget);
        expect(
          (await db.getAlerts()).singleWhere((alert) => alert.isActive).id,
          originalAlert.id,
        );

        // Single cancellation returns straight to E1 (no duplicate E5).
        await _tap(tester, 'Cancel – I’m fine');
        await _tap(tester, 'Yes, I’m fine');
        expect(find.byType(SosSentScreen), findsNothing);
        expect(
          find.textContaining(RegExp(r'^Good (morning|afternoon|evening)!$')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'opens E2 from Call 112 simulation: I’m OK stays on Call 112, while I need help and timeout return to existing E5',
      (tester) async {
        final fake = _FakeAccelerometerEngine()..install();
        addTearDown(fake.uninstall);

        await _launchApp(tester, role: AppRole.elder);
        await _holdSos(tester);
        await _tap(tester, 'Call 112 (simulation)');
        expect(find.byType(Call112SimulationScreen), findsOneWidget);

        // I’m OK returns cleanly to Call 112 simulation.
        await fake.emitFallSequence();
        await tester.pumpAndSettle();
        expect(find.byType(FallCheckScreen), findsOneWidget);

        await _tap(tester, 'I’m OK');
        expect(find.byType(FallCheckScreen), findsNothing);
        expect(find.byType(Call112SimulationScreen), findsOneWidget);

        // I need help dismisses Call 112 simulation and reveals the existing E5.
        await fake.emitFallSequence();
        await tester.pumpAndSettle();
        expect(find.byType(FallCheckScreen), findsOneWidget);

        await _tap(tester, 'I need help');
        expect(find.byType(FallCheckScreen), findsNothing);
        expect(find.byType(Call112SimulationScreen), findsNothing);
        expect(find.byType(SosSentScreen), findsOneWidget);

        // Timeout from Call 112 simulation also dismisses Call 112 and reveals existing E5.
        await _tap(tester, 'Call 112 (simulation)');
        expect(find.byType(Call112SimulationScreen), findsOneWidget);

        await fake.emitFallSequence();
        await tester.pumpAndSettle();
        expect(find.byType(FallCheckScreen), findsOneWidget);

        await tester.pump(GranPalDemoConstants.fallCheckCountdown);
        await tester.pumpAndSettle();
        expect(find.byType(FallCheckScreen), findsNothing);
        expect(find.byType(Call112SimulationScreen), findsNothing);
        expect(find.byType(SosSentScreen), findsOneWidget);

        // Single cancellation returns straight to E1 (no duplicate E5).
        await _tap(tester, 'Cancel – I’m fine');
        await _tap(tester, 'Yes, I’m fine');
        expect(find.byType(SosSentScreen), findsNothing);
        expect(
          find.textContaining(RegExp(r'^Good (morning|afternoon|evening)!$')),
          findsOneWidget,
        );
      },
    );

    testWidgets('does not open a duplicate E2 when E2 is already open', (
      tester,
    ) async {
      final fake = _FakeAccelerometerEngine()..install();
      addTearDown(fake.uninstall);

      await _launchApp(tester, role: AppRole.elder);

      await fake.emitFallSequence(startMs: 1000);
      await tester.pumpAndSettle();
      expect(find.byType(FallCheckScreen), findsOneWidget);

      // Emit a second fall past the 10-second cooldown while E2 is still open.
      await fake.emitFallSequence(startMs: 20000);
      await tester.pumpAndSettle();
      expect(find.byType(FallCheckScreen), findsOneWidget);

      // One tap on I’m OK closes E2 and returns straight to E1.
      await _tap(tester, 'I’m OK');
      expect(find.byType(FallCheckScreen), findsNothing);
      expect(
        find.textContaining(RegExp(r'^Good (morning|afternoon|evening)!$')),
        findsOneWidget,
      );
    });

    testWidgets(
      'does not run on S0 or Caregiver role, and pauses/resumes with app lifecycle',
      (tester) async {
        final fake = _FakeAccelerometerEngine()..install();
        addTearDown(fake.uninstall);

        // Start on S0 (no role selected).
        await _launchApp(tester, role: null);
        expect(fake.startCount, 0);
        await fake.emitFallSequence();
        await tester.pumpAndSettle();
        expect(find.byType(FallCheckScreen), findsNothing);

        // Choose Caregiver -> accelerometer still must not start or trigger.
        await _tap(tester, AppRole.caregiver.label);
        expect(fake.startCount, 0);
        await fake.emitFallSequence();
        await tester.pumpAndSettle();
        expect(find.byType(FallCheckScreen), findsNothing);

        // Switch to Elder via Demo Controls -> accelerometer starts.
        await tester.longPress(find.text('GranPal'));
        await tester.pumpAndSettle();
        await _tap(tester, 'Switch role (keep data)');
        await _tap(tester, AppRole.elder.label);
        expect(fake.startCount, 1);

        // Pause -> stops accelerometer and ignores samples.
        final stopsBeforePause = fake.stopCount;
        _sendLifecycle(tester, const [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]);
        await tester.pump();
        expect(fake.stopCount, stopsBeforePause + 1);
        await fake.emitFallSequence();
        await tester.pump();
        expect(find.byType(FallCheckScreen), findsNothing);

        // Resume -> restarts accelerometer and detects falls again.
        final startsBeforeResume = fake.startCount;
        _sendLifecycle(tester, const [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]);
        await tester.pumpAndSettle();
        expect(fake.startCount, startsBeforeResume + 1);

        await fake.emitFallSequence();
        await tester.pumpAndSettle();
        expect(find.byType(FallCheckScreen), findsOneWidget);
        await _tap(tester, 'I’m OK');

        // Switch role (keep data) navigates to S0, which stops the accelerometer.
        final stopsBeforeSwitch = fake.stopCount;
        await tester.longPress(find.text('GranPal'));
        await tester.pumpAndSettle();
        await _tap(tester, 'Switch role (keep data)');
        expect(fake.stopCount, stopsBeforeSwitch + 1);
      },
    );

    testWidgets(
      'unavailable accelerometer attempts start once per elder session without retrying on repo updates',
      (tester) async {
        final fake = _FakeAccelerometerEngine(grantStart: false)..install();
        addTearDown(fake.uninstall);

        await _launchApp(tester, role: AppRole.elder);
        expect(fake.startCount, 1);

        // Trigger repository updates (snoozing a medication) -> must not retry start.
        await _tap(tester, 'Open reminder');
        await _tap(tester, 'Remind me later');
        expect(fake.startCount, 1);
      },
    );
  });
}
