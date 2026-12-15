import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/data.dart';
import 'package:granpal/main.dart';
import 'package:granpal/services/elder_location_service.dart';
import 'package:granpal/widgets/molecules/granpal_map_card.dart';
import 'package:material_ui/material_ui.dart';

class _FakeLocationChannel {
  _FakeLocationChannel(this.messenger, {this.grantStart = true});

  final TestDefaultBinaryMessenger messenger;
  bool grantStart;
  final List<bool> startPermissionFlags = [];
  int stopCount = 0;

  void install() {
    messenger.setMockMethodCallHandler(ElderLocationService.channel, (
      call,
    ) async {
      switch (call.method) {
        case 'start':
          final args = Map<Object?, Object?>.from(call.arguments as Map);
          startPermissionFlags.add(args['requestPermission'] as bool);
          return grantStart;
        case 'stop':
          stopCount++;
          return null;
        default:
          return null;
      }
    });
  }

  Future<void> emitFix({
    required double latitude,
    required double longitude,
    String label = '',
  }) async {
    final encoded = const StandardMethodCodec().encodeMethodCall(
      MethodCall('onLocation', <String, Object>{
        'latitude': latitude,
        'longitude': longitude,
        'label': label,
      }),
    );
    await messenger.handlePlatformMessage(
      ElderLocationService.channel.name,
      encoded,
      (_) {},
    );
  }

  void uninstall() {
    messenger.setMockMethodCallHandler(ElderLocationService.channel, null);
    ElderLocationService.resetForTest();
  }
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).hitTestable());
  await tester.pumpAndSettle();
}

Future<void> _tab(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(NavigationDestination, label));
  await tester.pumpAndSettle();
}

Future<void> _chooseDemoAction(WidgetTester tester, String label) async {
  await tester.longPress(find.text('GranPal'));
  await tester.pumpAndSettle();
  await _tap(tester, label);
}

void main() {
  setUp(() {
    GranPalMapCard.tileSource = MapTileSource.none;
  });

  tearDown(() {
    GranPalMapCard.tileSource = MapTileSource.openStreetMap;
    ElderLocationService.resetForTest();
  });

  group('ElderLocationService wrapper (Stage 10)', () {
    test(
      'returns false and does not throw when no native handler exists',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        expect(await ElderLocationService.start(onLocation: (_) {}), isFalse);
        await expectLater(ElderLocationService.stop(), completes);
      },
    );

    test('delivers valid fixes, formats blank labels as coordinates, and ignores invalid values', () async {
      final binding = TestWidgetsFlutterBinding.ensureInitialized();
      final fake = _FakeLocationChannel(binding.defaultBinaryMessenger)
        ..install();
      addTearDown(fake.uninstall);

      final received = <ElderLocationFix>[];
      expect(
        await ElderLocationService.start(
          onLocation: received.add,
          requestPermission: true,
        ),
        isTrue,
      );
      expect(fake.startPermissionFlags, [true]);

      await fake.emitFix(
        latitude: 37.9715,
        longitude: 23.7257,
        label: 'Dionysiou Areopagitou, Athens',
      );
      await fake.emitFix(latitude: 37.9838, longitude: 23.7275, label: '  ');
      await fake.emitFix(latitude: 120.0, longitude: 23.7275, label: 'Invalid');
      await fake.emitFix(
        latitude: double.nan,
        longitude: 23.7275,
        label: 'NaN',
      );

      expect(received, hasLength(2));
      expect(received[0].label, 'Dionysiou Areopagitou, Athens');
      expect(received[0].latitude, 37.9715);
      expect(received[0].longitude, 23.7257);
      expect(received[1].label, '37.9838, 23.7275');

      await ElderLocationService.stop();
      expect(fake.stopCount, 1);
      await fake.emitFix(
        latitude: 37.99,
        longitude: 23.73,
        label: 'After stop',
      );
      expect(received, hasLength(2));
    });
  });

  group('Elder GPS updates persist and show on C1, C2, and C5 (Stage 10)', () {
    testWidgets(
      'elder requests permission once, saves GPS fix, and shows it on C1, C2, and C5',
      (tester) async {
        final fake = _FakeLocationChannel(tester.binding.defaultBinaryMessenger)
          ..install();
        addTearDown(fake.uninstall);
        await tester.binding.setSurfaceSize(const Size(412, 917));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final now = DateTime(2026, 12, 10, 14, 5);
        final db = InMemoryGranPalDatabase();
        await db.initialize(referenceTime: now);
        await db.saveSettings(const AppSettings(selectedRole: AppRole.elder));
        await tester.pumpWidget(GranPalApp(database: db, clock: () => now));
        await tester.pumpAndSettle();

        expect(fake.startPermissionFlags, [true]);

        // Emulator Location panel sets Grandpa near Acropolis.
        await fake.emitFix(
          latitude: 37.9715,
          longitude: 23.7257,
          label: 'Acropolis, Athens',
        );
        await tester.pumpAndSettle();

        // Trigger SOS so C5 captures the new GPS location as well.
        await _chooseDemoAction(tester, 'Trigger fall');
        await _tap(tester, 'I need help');
        expect(find.text('Acropolis, Athens'), findsOneWidget);

        // Return to E1 via Android Back and switch to Caregiver -> C1, C2, and C5 show the new place.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await _chooseDemoAction(tester, 'Switch role (keep data)');
        await _tap(tester, AppRole.caregiver.label);

        // C1 Home tab Map Card shows the updated GPS location.
        expect(find.text('Acropolis, Athens'), findsOneWidget);
        expect(find.text('Updated just now'), findsOneWidget);

        // C2 Location tab Map Card shows the updated GPS location.
        await _tab(tester, 'Location');
        expect(find.text('Acropolis, Athens'), findsWidgets);

        // C5 Emergency alert shows the new location captured with the alert.
        await _tap(tester, 'Grandpa needs help');
        expect(find.text('Acropolis, Athens'), findsOneWidget);

        // Pausing stops GPS updates; resuming restarts them.
        final stopsBeforePause = fake.stopCount;
        for (final state in const [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await tester.pump();
        expect(fake.stopCount, stopsBeforePause + 1);

        final startsBeforeResume = fake.startPermissionFlags.length;
        for (final state in const [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await tester.pumpAndSettle();
        expect(fake.startPermissionFlags.length, startsBeforeResume + 1);
      },
    );

    testWidgets(
      'caregiver does not prompt for permission, keeps seeded place until coordinates move, then updates live',
      (tester) async {
        final fake = _FakeLocationChannel(tester.binding.defaultBinaryMessenger)
          ..install();
        addTearDown(fake.uninstall);
        await tester.binding.setSurfaceSize(const Size(412, 917));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final now = DateTime(2026, 12, 10, 14, 5);
        final db = InMemoryGranPalDatabase();
        await db.initialize(referenceTime: now);
        await db.saveSettings(
          const AppSettings(selectedRole: AppRole.caregiver),
        );
        await tester.pumpWidget(GranPalApp(database: db, clock: () => now));
        await tester.pumpAndSettle();

        expect(fake.startPermissionFlags, [false]);
        expect(find.text('Near Syntagma, Athens'), findsOneWidget);

        // Initial cached emulator reading does not clobber seeded Athens data.
        await fake.emitFix(
          latitude: 37.4220,
          longitude: -122.0841,
          label: 'Mountain View, California',
        );
        await tester.pumpAndSettle();
        expect(find.text('Near Syntagma, Athens'), findsOneWidget);

        // Setting a new location in Extended Controls updates C1 and C2 live.
        await _tab(tester, 'Location');
        await fake.emitFix(
          latitude: 37.9842,
          longitude: 23.7281,
          label: 'Omonia, Athens',
        );
        await tester.pumpAndSettle();
        expect(find.text('Omonia, Athens'), findsWidgets);
        expect(find.text('Updated just now'), findsWidgets);
      },
    );

    testWidgets(
      'denied location permission keeps seeded location without re-prompting in a loop',
      (tester) async {
        final fake = _FakeLocationChannel(
          tester.binding.defaultBinaryMessenger,
          grantStart: false,
        )..install();
        addTearDown(fake.uninstall);
        await tester.binding.setSurfaceSize(const Size(412, 917));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final now = DateTime(2026, 12, 10, 14, 5);
        final db = InMemoryGranPalDatabase();
        await db.initialize(referenceTime: now);
        await db.saveSettings(const AppSettings(selectedRole: AppRole.elder));
        await tester.pumpWidget(GranPalApp(database: db, clock: () => now));
        await tester.pumpAndSettle();

        // Asked once on Elder entry; further repo updates do not re-prompt.
        expect(fake.startPermissionFlags, [true]);
        await _tap(tester, 'Open reminder');
        await _tap(tester, 'Remind me later');
        expect(fake.startPermissionFlags, [true]);

        final grandpa = (await db.getPeople()).singleWhere(
          (person) => person.id == GranPalDemoConstants.defaultElderId,
        );
        expect(grandpa.lastKnownLocation?.label, 'Near Syntagma, Athens');
      },
    );

    testWidgets(
      'survives Android pause/resume while the system location permission dialog is open',
      (tester) async {
        final completer = Completer<bool>();
        final startFlags = <bool>[];
        var granted = false;
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(ElderLocationService.channel, (
          call,
        ) async {
          if (call.method == 'start') {
            final args = Map<Object?, Object?>.from(call.arguments as Map);
            final ask = args['requestPermission'] as bool;
            startFlags.add(ask);
            if (ask) return completer.future;
            return granted;
          }
          return null;
        });
        addTearDown(() {
          messenger.setMockMethodCallHandler(
            ElderLocationService.channel,
            null,
          );
          ElderLocationService.resetForTest();
        });

        await tester.binding.setSurfaceSize(const Size(412, 917));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final now = DateTime(2026, 12, 10, 14, 5);
        final db = InMemoryGranPalDatabase();
        await db.initialize(referenceTime: now);
        await db.saveSettings(const AppSettings(selectedRole: AppRole.elder));
        await tester.pumpWidget(GranPalApp(database: db, clock: () => now));
        await tester.pumpAndSettle();

        expect(startFlags, [true]);

        // System permission dialog briefly pauses MainActivity before Allow returns.
        for (final state in const [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await tester.pump();

        granted = true;
        completer.complete(true);
        await tester.pump();

        for (final state in const [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await tester.pumpAndSettle();

        // Resuming starts cleanly with requestPermission: false and receives fixes.
        expect(startFlags.last, isFalse);
        final encoded = const StandardMethodCodec().encodeMethodCall(
          const MethodCall('onLocation', <String, Object>{
            'latitude': 37.9715,
            'longitude': 23.7257,
            'label': 'Plaka, Athens',
          }),
        );
        await messenger.handlePlatformMessage(
          ElderLocationService.channel.name,
          encoded,
          (_) {},
        );
        await tester.pumpAndSettle();

        final grandpa = (await db.getPeople()).singleWhere(
          (person) => person.id == GranPalDemoConstants.defaultElderId,
        );
        expect(grandpa.lastKnownLocation?.label, 'Plaka, Athens');
      },
    );
  });
}
