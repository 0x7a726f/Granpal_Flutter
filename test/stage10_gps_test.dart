import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart' show Placemark;
// The plugin's own base classes, only to stand in for Android's geocoder.
// ignore: depend_on_referenced_packages
import 'package:geocoding_platform_interface/geocoding_platform_interface.dart'
    as platform;
import 'package:granpal/data/data.dart';
import 'package:granpal/main.dart';
import 'package:granpal/services/elder_location_service.dart';
import 'package:material_ui/material_ui.dart';

class _FakeLocationEngine implements LocationEngine {
  _FakeLocationEngine({this.grantStart = true, this.startResult});

  bool grantStart;

  /// When set, decides start()'s answer, e.g. a permission dialog still open.
  final Future<bool> Function(bool requestPermission)? startResult;
  final List<bool> startPermissionFlags = [];
  int stopCount = 0;
  LocationFixCallback? _onFix;
  LocationEngine? _previous;

  void install() {
    _previous = ElderLocationService.engine;
    ElderLocationService.engine = this;
  }

  @override
  Future<bool> start({
    required bool requestPermission,
    required LocationFixCallback onFix,
  }) async {
    startPermissionFlags.add(requestPermission);
    final started =
        await (startResult?.call(requestPermission) ??
            Future.value(grantStart));
    _onFix = started ? onFix : null;
    return started;
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }

  Future<void> emitFix({
    required double latitude,
    required double longitude,
    String label = '',
  }) async {
    _onFix?.call(latitude, longitude, label);
  }

  void uninstall() {
    final previous = _previous;
    if (previous != null) ElderLocationService.engine = previous;
    ElderLocationService.resetForTest();
  }
}

/// Android without internet: a street name question never gets an answer.
class _OfflineGeocoding extends platform.GeocodingPlatformFactory {
  @override
  platform.Geocoding createGeocoding(platform.GeocodingCreationParams params) =>
      _OfflineGeocoder(params);
}

class _OfflineGeocoder extends platform.Geocoding {
  _OfflineGeocoder(super.params) : super.implementation();

  @override
  Future<List<Placemark>> placemarkFromCoordinates(
    double latitude,
    double longitude, {
    Locale? locale,
  }) => Completer<List<Placemark>>().future;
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
  tearDown(() {
    ElderLocationService.resetForTest();
  });

  group('Place labels from Android\'s geocoder (geocoding package)', () {
    testWidgets('gives up after 2 seconds without internet', (tester) async {
      platform.GeocodingPlatformFactory.instance = _OfflineGeocoding();
      String? answer;
      unawaited(
        PackageLocationEngine.placeLabel(
          37.9755,
          23.7348,
        ).then((label) => answer = label),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(answer, isNull);
      // Empty means: show the coordinates.
      await tester.pump(const Duration(seconds: 1));
      expect(answer, isEmpty);
    });

    String? label(Placemark place) =>
        PackageLocationEngine.formatPlacemark(place);

    test('uses "street, city" like the seeded "Near Syntagma, Athens"', () {
      expect(
        label(
          const Placemark(
            name: '2',
            thoroughfare: 'Platia Sintagmatos',
            locality: 'Athina',
            country: 'Greece',
          ),
        ),
        'Platia Sintagmatos, Athina',
      );
    });

    test('falls back to the area or a place name, then the region', () {
      expect(
        label(const Placemark(subLocality: 'Plaka', locality: 'Athina')),
        'Plaka, Athina',
      );
      // A house number alone is not a useful place name.
      expect(
        label(const Placemark(name: '12-14', administrativeArea: 'Attica')),
        'Attica',
      );
      expect(
        label(const Placemark(name: 'Acropolis', country: 'Greece')),
        'Acropolis, Greece',
      );
    });

    test('returns null when Android knows nothing about the place', () {
      expect(label(const Placemark()), isNull);
      expect(PackageLocationEngine.formatPlacemark(null), isNull);
    });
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
      TestWidgetsFlutterBinding.ensureInitialized();
      final fake = _FakeLocationEngine()..install();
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
        final fake = _FakeLocationEngine()..install();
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
        final fake = _FakeLocationEngine()..install();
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
        final fake = _FakeLocationEngine(grantStart: false)..install();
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
      'Switch role (keep data) does not re-prompt denied location permission, while Reset demo data does',
      (tester) async {
        final fake = _FakeLocationEngine(grantStart: false)..install();
        addTearDown(fake.uninstall);
        await tester.binding.setSurfaceSize(const Size(412, 917));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final now = DateTime(2026, 12, 10, 14, 5);
        final db = InMemoryGranPalDatabase();
        await db.initialize(referenceTime: now);
        await db.saveSettings(const AppSettings(selectedRole: AppRole.elder));
        await tester.pumpWidget(GranPalApp(database: db, clock: () => now));
        await tester.pumpAndSettle();

        // Elder denies permission on first entry.
        expect(fake.startPermissionFlags, [true]);

        // Switch role (keep data) -> Caregiver -> Switch role (keep data) -> Elder:
        // must NOT re-prompt for location permission.
        await _chooseDemoAction(tester, 'Switch role (keep data)');
        await _tap(tester, AppRole.caregiver.label);
        expect(fake.startPermissionFlags, [true, false]);

        await _chooseDemoAction(tester, 'Switch role (keep data)');
        await _tap(tester, AppRole.elder.label);
        expect(fake.startPermissionFlags, [true, false, false]);

        // Reset demo data -> Caregiver -> Switch role -> Elder:
        // starting on Caregiver must not consume Elder's first permission prompt.
        await _chooseDemoAction(tester, 'Reset demo data');
        await _tap(tester, 'Reset');
        await _tap(tester, AppRole.caregiver.label);
        expect(fake.startPermissionFlags, [true, false, false, false]);
        await _chooseDemoAction(tester, 'Switch role (keep data)');
        await _tap(tester, AppRole.elder.label);
        expect(fake.startPermissionFlags, [true, false, false, false, true]);
      },
    );

    testWidgets(
      'survives Android pause/resume while the system location permission dialog is open',
      (tester) async {
        final completer = Completer<bool>();
        var granted = false;
        final fake = _FakeLocationEngine(
          startResult: (ask) => ask ? completer.future : Future.value(granted),
        )..install();
        addTearDown(fake.uninstall);
        final startFlags = fake.startPermissionFlags;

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
        await fake.emitFix(
          latitude: 37.9715,
          longitude: 23.7257,
          label: 'Plaka, Athens',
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
