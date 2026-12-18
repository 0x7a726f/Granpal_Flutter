import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/data.dart';
import 'package:granpal/theme/theme.dart';
import 'package:granpal/widgets/molecules/granpal_map_card.dart';
import 'package:material_ui/material_ui.dart';

final _now = DateTime(2026, 12, 10, 14, 5);
final _location = LocationSnapshot(
  label: 'Near Syntagma, Athens',
  latitude: 37.9755,
  longitude: 23.7348,
  updatedAt: _now.subtract(const Duration(minutes: 2)),
);

Future<void> _pump(WidgetTester tester, Widget card) async {
  await tester.binding.setSurfaceSize(const Size(412, 917));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: GranPalTheme.light(),
      home: Scaffold(
        body: ListView(padding: const EdgeInsets.all(24), children: [card]),
      ),
    ),
  );
  await tester.pump();
}

/// A tile provider that counts how many are made and closed, and serves a
/// 1 px picture instead of using the network.
class _CountingTileProvider extends TileProvider {
  _CountingTileProvider() {
    made++;
  }

  static int made = 0;
  static int closed = 0;

  static final _pixel = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
  );

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(_pixel);

  @override
  void dispose() {
    closed++;
    super.dispose();
  }
}

Rect _mapRect(WidgetTester tester) =>
    tester.getRect(find.byType(ClipRRect).first);

void main() {
  // These tests use the real map widget; its tiles come from memory, never
  // from the internet. Other test files keep the drawn map (see
  // `test/flutter_test_config.dart`).
  setUp(() {
    GranPalMapCard.tileSource = MapTileSource.openStreetMap;
    GranPalMapCard.tileProviderFactory = _CountingTileProvider.new;
  });

  tearDown(() {
    GranPalMapCard.tileSource = MapTileSource.none;
    GranPalMapCard.tileProviderFactory = GranPalMapCard.defaultTileProvider;
  });

  testWidgets('a map keeps one tile connection while the label changes', (
    tester,
  ) async {
    _CountingTileProvider.made = 0;
    _CountingTileProvider.closed = 0;
    GranPalMapCard.tileProviderFactory = _CountingTileProvider.new;

    // The minute clock redraws the card with a new time: same connection.
    for (var minutes = 0; minutes < 3; minutes++) {
      await _pump(
        tester,
        GranPalMapCard(
          location: _location,
          now: _now.add(Duration(minutes: minutes)),
        ),
      );
      expect(find.text('Updated ${2 + minutes} min ago'), findsOneWidget);
    }
    expect(_CountingTileProvider.made, 1);
    expect(_CountingTileProvider.closed, 0);

    // Leaving the screen closes it.
    await tester.pumpWidget(const SizedBox());
    expect(_CountingTileProvider.closed, 1);
  });

  testWidgets('the OpenStreetMap credit opens the licence page', (
    tester,
  ) async {
    const channel = MethodChannel('granpal/links');
    final messenger = tester.binding.defaultBinaryMessenger;
    final opened = <Object?>[];
    var browserAvailable = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      opened.add('${call.method} ${call.arguments}');
      return browserAvailable;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    var cardTaps = 0;
    await _pump(
      tester,
      GranPalMapCard(location: _location, now: _now, onTap: () => cardTaps++),
    );
    final credit = find.byKey(GranPalMapCard.attributionKey);

    // On C1 the credit opens the licence, not the Location tab.
    await tester.tap(credit);
    await tester.pumpAndSettle();
    expect(opened, ['open https://www.openstreetmap.org/copyright']);
    expect(cardTaps, 0);
    expect(find.byType(SnackBar), findsNothing);

    // Without a browser (the web preview), a snackbar gives the address.
    browserAvailable = false;
    await tester.tap(credit);
    await tester.pump();
    expect(
      find.text(
        'Map data © OpenStreetMap contributors. '
        'Licence: openstreetmap.org/copyright',
      ),
      findsOneWidget,
    );

    // On C2 screen readers announce it as a link. (On C1 the whole card is
    // one button that opens the Location tab.)
    await tester.pumpWidget(const SizedBox());
    await _pump(
      tester,
      GranPalMapCard(
        location: _location,
        now: _now,
        size: MapCardSize.large,
        interactive: true,
      ),
    );
    expect(
      tester.getSemantics(credit),
      matchesSemantics(
        isLink: true,
        hasTapAction: true,
        label: '© OpenStreetMap contributors, opens the map licence',
      ),
    );
  });

  testWidgets('the three Figma sizes keep their map heights', (tester) async {
    for (final (size, height) in [
      (MapCardSize.small, 152.0),
      (MapCardSize.medium, 216.0),
      (MapCardSize.large, 464.0),
    ]) {
      await _pump(
        tester,
        GranPalMapCard(location: _location, now: _now, size: size),
      );
      expect(_mapRect(tester).height, height);
      expect(_mapRect(tester).width, 364);
    }
  });

  testWidgets('a still card shows OpenStreetMap, the footer and opens C2', (
    tester,
  ) async {
    var taps = 0;
    await _pump(
      tester,
      GranPalMapCard(location: _location, now: _now, onTap: () => taps++),
    );
    expect(find.byType(FlutterMap), findsOneWidget);
    final tiles = tester.widget<TileLayer>(find.byType(TileLayer));
    expect(tiles.urlTemplate, GranPalMapCard.tileUrl);
    expect(find.text(GranPalMapCard.attribution), findsOneWidget);
    expect(find.text('Near Syntagma, Athens'), findsOneWidget);
    expect(find.text('Updated 2 min ago'), findsOneWidget);
    // The dot sits in the middle of the map, as in Figma.
    expect(
      tester.getCenter(find.byKey(GranPalMapCard.locationDotKey)),
      _mapRect(tester).center,
    );
    expect(find.byTooltip('Centre on the location'), findsNothing);

    // Dragging a still map scrolls nothing inside it; a tap opens C2.
    await tester.drag(find.byType(FlutterMap), const Offset(80, 0));
    await tester.pump();
    expect(
      tester.getCenter(find.byKey(GranPalMapCard.locationDotKey)),
      _mapRect(tester).center,
    );
    await tester.tap(find.byType(FlutterMap));
    expect(taps, 1);
  });

  testWidgets('the C2 map pans and the centre button brings it back', (
    tester,
  ) async {
    await _pump(
      tester,
      GranPalMapCard(
        location: _location,
        now: _now,
        size: MapCardSize.large,
        interactive: true,
      ),
    );
    final centre = _mapRect(tester).center;
    final dot = find.byKey(GranPalMapCard.locationDotKey);
    expect(tester.getCenter(dot), centre);

    await tester.drag(find.byType(FlutterMap), const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(tester.getCenter(dot).dx, lessThan(centre.dx - 50));

    await tester.tap(find.byTooltip('Centre on the location'));
    await tester.pumpAndSettle();
    expect(tester.getCenter(dot).dx, closeTo(centre.dx, 0.5));
    expect(tester.getCenter(dot).dy, closeTo(centre.dy, 0.5));
  });

  testWidgets('no location shows Figma’s drawn map without a dot', (
    tester,
  ) async {
    await _pump(tester, GranPalMapCard(location: null, now: _now));
    expect(find.byType(FlutterMap), findsNothing);
    expect(find.byKey(GranPalMapCard.locationDotKey), findsNothing);
    expect(find.text('Location unavailable'), findsOneWidget);
    expect(find.text('No location has been shared.'), findsOneWidget);
  });

  testWidgets('without tiles the drawn map still marks the location', (
    tester,
  ) async {
    GranPalMapCard.tileSource = MapTileSource.none;
    await _pump(tester, GranPalMapCard(location: _location, now: _now));
    expect(find.byType(FlutterMap), findsNothing);
    expect(find.text(GranPalMapCard.attribution), findsNothing);
    expect(
      tester.getCenter(find.byKey(GranPalMapCard.locationDotKey)),
      _mapRect(tester).center,
    );
  });

  testWidgets('fitHeight gives up map height instead of overflowing', (
    tester,
  ) async {
    for (final (room, mapHeight) in [(300.0, 248.0), (900.0, 464.0)]) {
      await tester.binding.setSurfaceSize(const Size(412, 917));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: GranPalTheme.light(),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: 364,
                height: room,
                child: GranPalMapCard(
                  location: _location,
                  now: _now,
                  size: MapCardSize.large,
                  interactive: true,
                  fitHeight: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      // 300 dp: 8 dp gap and the 44 dp footer leave 248 dp for the map.
      // 900 dp: the map stops at Figma's Large 464 dp.
      expect(_mapRect(tester).height, mapHeight);
      expect(find.text('Near Syntagma, Athens'), findsOneWidget);
    }
  });

  testWidgets(
    'toggling fitHeight preserves pan position and keeps one tile provider',
    (tester) async {
      _CountingTileProvider.made = 0;
      _CountingTileProvider.closed = 0;
      GranPalMapCard.tileProviderFactory = _CountingTileProvider.new;

      await tester.binding.setSurfaceSize(const Size(412, 917));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final mapCardKey = GlobalKey();
      final fitNotifier = ValueNotifier<bool>(true);
      addTearDown(fitNotifier.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: GranPalTheme.light(),
          home: Scaffold(
            body: ValueListenableBuilder<bool>(
              valueListenable: fitNotifier,
              builder: (context, fit, _) {
                final card = GranPalMapCard(
                  key: mapCardKey,
                  location: _location,
                  now: _now,
                  size: fit ? MapCardSize.large : MapCardSize.medium,
                  interactive: true,
                  fitHeight: fit,
                );
                if (!fit) {
                  return ListView(
                    padding: const EdgeInsets.all(24),
                    children: [card],
                  );
                }
                return Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [Flexible(child: card)],
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final mapStateBefore = tester.state(find.byType(FlutterMap));
      final dot = find.byKey(GranPalMapCard.locationDotKey);
      await tester.drag(find.byType(FlutterMap), const Offset(-120, 0));
      await tester.pumpAndSettle();
      final pannedOffsetFromCenter =
          tester.getCenter(dot).dx - _mapRect(tester).center.dx;
      expect(pannedOffsetFromCenter, lessThan(-50));

      // Flip from fitted Column -> scrollable ListView -> fitted Column.
      fitNotifier.value = false;
      await tester.pumpAndSettle();
      expect(
        identical(tester.state(find.byType(FlutterMap)), mapStateBefore),
        isTrue,
      );
      expect(_CountingTileProvider.made, 1);
      expect(_CountingTileProvider.closed, 0);
      expect(
        tester.getCenter(dot).dx - _mapRect(tester).center.dx,
        closeTo(pannedOffsetFromCenter, 2),
      );

      fitNotifier.value = true;
      await tester.pumpAndSettle();
      expect(
        identical(tester.state(find.byType(FlutterMap)), mapStateBefore),
        isTrue,
      );
      expect(_CountingTileProvider.made, 1);
      expect(_CountingTileProvider.closed, 0);
      expect(
        tester.getCenter(dot).dx - _mapRect(tester).center.dx,
        closeTo(pannedOffsetFromCenter, 2),
      );
    },
  );
}
