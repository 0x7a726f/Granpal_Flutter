import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models/location_snapshot.dart';
import '../../services/map_licence.dart';
import '../../theme/theme.dart';

/// The three Figma Map Card sizes (GranPal/Map Card, 94:509).
enum MapCardSize {
  /// 152 dp map, on the C1 dashboard.
  small(152),

  /// 216 dp map, on the C5 emergency alert.
  medium(216),

  /// 464 dp map, on the C2 Location tab.
  large(464);

  const MapCardSize(this.mapHeight);

  /// Height of the map area (the footer adds its own height below it).
  final double mapHeight;
}

/// Where map tiles come from. [GranPalMapCard.tileSource] is set to
/// [none] in widget tests so no test tries to reach the internet.
enum MapTileSource {
  /// OpenStreetMap tiles over the internet (the app).
  openStreetMap,

  /// Only Figma's drawn map, with no network use (tests).
  none,
}

/// Figma Map Card: a map with Grandpa's location dot, and below it the
/// place name and update time (F6 "view the latest location on an
/// interactive map").
///
/// Figma draws a placeholder map with the `map/*` tokens and notes that it
/// "stands in for a Google Maps / flutter_map widget in Phase C". We show a
/// real OpenStreetMap map (via `flutter_map`, no API key). Figma's drawing
/// is still used when there is no location, and as the colour behind the
/// tiles while they load or when the phone is offline.
///
/// [interactive] lets the caregiver pan and pinch-zoom (C2) and shows a
/// button that centres the map on the location again. Small and Medium
/// cards stay still so the page scrolls normally; [onTap] makes the whole
/// card a button (C1 opens the Location tab).
///
/// [fitHeight] lets the map give up height when the card gets less room
/// than it needs, so the card never overflows; the map never grows past the
/// [size]'s height. C2 uses it so Get directions stays on screen.
class GranPalMapCard extends StatefulWidget {
  const GranPalMapCard({
    super.key,
    required this.location,
    required this.now,
    this.size = MapCardSize.small,
    this.interactive = false,
    this.fitHeight = false,
    this.onTap,
  });

  /// Tile source for every Map Card. Tests set this to [MapTileSource.none].
  static MapTileSource tileSource = MapTileSource.openStreetMap;

  /// OpenStreetMap's standard tile server.
  static const String tileUrl =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  /// Sent with every tile request, as the OpenStreetMap tile policy asks.
  static const String userAgentPackageName = 'com.granpal.app';

  /// Makes the tile provider (and with it the HTTP connection) of one map.
  /// Called once per map while it is on screen. Tests swap in a provider
  /// that counts how many are made and never uses the network.
  @visibleForTesting
  static TileProvider Function() tileProviderFactory = defaultTileProvider;

  static TileProvider defaultTileProvider() =>
      NetworkTileProvider(silenceExceptions: true);

  /// Street level: about 400 m across a 364 dp card.
  static const double zoom = 16;

  /// Finds the location dot in tests.
  static const Key locationDotKey = ValueKey('granpal-map-location-dot');

  /// Credit that OpenStreetMap's licence asks every map to show.
  static const String attribution = '© OpenStreetMap contributors';

  /// Finds the credit (a link to the map licence) in tests.
  static const Key attributionKey = _Attribution.creditKey;

  final LocationSnapshot? location;

  /// The app clock, so "Updated 2 min ago" matches the rest of the app.
  final DateTime now;

  final MapCardSize size;
  final bool interactive;
  final bool fitHeight;
  final VoidCallback? onTap;

  @override
  State<GranPalMapCard> createState() => _GranPalMapCardState();
}

class _GranPalMapCardState extends State<GranPalMapCard> {
  final MapController _controller = MapController();

  /// Preserves the FlutterMap camera and OpenStreetMap tile provider when
  /// [GranPalMapCard.fitHeight] toggles the Flexible wrapper around the map.
  final GlobalKey _mapKey = GlobalKey();

  @override
  void didUpdateWidget(GranPalMapCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.location;
    final next = widget.location;
    // A new shared location moves the map to it.
    if (next != null &&
        old != null &&
        (old.latitude != next.latitude || old.longitude != next.longitude) &&
        _showsLiveMap) {
      _recentre();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _showsLiveMap =>
      widget.location != null &&
      GranPalMapCard.tileSource == MapTileSource.openStreetMap;

  LatLng get _point =>
      LatLng(widget.location!.latitude, widget.location!.longitude);

  void _recentre() =>
      _controller.move(_point, GranPalMapCard.zoom, id: 'recentre');

  @override
  Widget build(BuildContext context) {
    final location = widget.location;
    final title = location?.label ?? 'Location unavailable';
    final subtitle =
        location?.relativeUpdatedLabel(referenceTime: widget.now) ??
        'No location has been shared.';

    Widget map = ClipRRect(
      key: _mapKey,
      borderRadius: BorderRadius.circular(GranPalRadii.radius16),
      child: SizedBox(
        height: widget.fitHeight ? double.infinity : widget.size.mapHeight,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_showsLiveMap) _liveMap() else _DrawnMap(),
            if (location != null && !_showsLiveMap)
              const Center(child: _LocationDot()),
            if (_showsLiveMap) const _Attribution(),
            if (_showsLiveMap && widget.interactive)
              Positioned(
                top: GranPalSpacing.space12,
                right: GranPalSpacing.space12,
                child: _RecentreButton(onPressed: _recentre),
              ),
          ],
        ),
      ),
    );

    // The map itself is a picture for screen readers; the footer text below
    // says where Grandpa is.
    map = widget.interactive
        ? Semantics(label: 'Map of $title', child: map)
        : ExcludeSemantics(child: map);
    if (widget.fitHeight) {
      map = Flexible(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: widget.size.mapHeight),
          child: map,
        ),
      );
    }

    final card = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        map,
        const SizedBox(height: GranPalSpacing.space8),
        Text(
          title,
          style: GranPalTextStyles.labelDefault.copyWith(
            color: GranPalColors.textPrimary,
          ),
        ),
        Text(
          subtitle,
          style: GranPalTextStyles.caption.copyWith(
            color: GranPalColors.textSecondary,
          ),
        ),
      ],
    );

    final onTap = widget.onTap;
    if (onTap == null) return card;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(GranPalRadii.radius16),
        child: card,
      ),
    );
  }

  Widget _liveMap() {
    final map = FlutterMap(
      mapController: _controller,
      options: MapOptions(
        initialCenter: _point,
        initialZoom: GranPalMapCard.zoom,
        minZoom: 3,
        maxZoom: 19,
        backgroundColor: GranPalColors.mapBase,
        interactionOptions: InteractionOptions(
          flags: widget.interactive
              ? InteractiveFlag.all & ~InteractiveFlag.rotate
              : InteractiveFlag.none,
        ),
      ),
      children: [
        const _OpenStreetMapTiles(),
        MarkerLayer(
          markers: [
            Marker(
              point: _point,
              width: _LocationDot.haloSize,
              height: _LocationDot.haloSize,
              child: const _LocationDot(),
            ),
          ],
        ),
      ],
    );
    // A still map must not catch the taps and drags of the page around it.
    return widget.interactive ? map : IgnorePointer(child: map);
  }
}

/// The OpenStreetMap tile layer, with one tile provider for as long as the
/// map is on screen.
///
/// A provider made in `build` would open a new HTTP connection every time
/// the card redraws (for example when "Updated 2 min ago" changes each
/// minute) and never close the old one: `TileLayer` closes only the
/// provider it has when it is removed. Here the provider is made once, and
/// `TileLayer` closes it when this map leaves the screen.
class _OpenStreetMapTiles extends StatefulWidget {
  const _OpenStreetMapTiles();

  @override
  State<_OpenStreetMapTiles> createState() => _OpenStreetMapTilesState();
}

class _OpenStreetMapTilesState extends State<_OpenStreetMapTiles> {
  late final TileProvider _provider = GranPalMapCard.tileProviderFactory();

  @override
  Widget build(BuildContext context) => TileLayer(
    urlTemplate: GranPalMapCard.tileUrl,
    userAgentPackageName: GranPalMapCard.userAgentPackageName,
    tileProvider: _provider,
  );
}

/// Figma's location marker: a 16 dp green dot with a 2 dp white ring on a
/// 40 dp light-green halo at 80 % opacity.
class _LocationDot extends StatelessWidget {
  const _LocationDot() : super(key: GranPalMapCard.locationDotKey);

  static const double haloSize = 40;
  static const double dotSize = 16;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: haloSize,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: GranPalColors.statePressed.withValues(alpha: 0.8),
          ),
        ),
        Container(
          width: dotSize + 2 * GranPalStrokes.stroke2,
          height: dotSize + 2 * GranPalStrokes.stroke2,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: GranPalColors.actionPrimary,
            border: Border.all(
              color: GranPalColors.textOnAction,
              width: GranPalStrokes.stroke2,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Figma's map drawing (`map/base`, `map/road`, `map/park`). The roads sit
/// at the same fractions of the card as in Figma, so they scale with it.
class _DrawnMap extends StatelessWidget {
  @override
  Widget build(BuildContext context) =>
      const CustomPaint(painter: _DrawnMapPainter(), child: SizedBox.expand());
}

class _DrawnMapPainter extends CustomPainter {
  const _DrawnMapPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    Rect inset(double l, double t, double r, double b) =>
        Rect.fromLTRB(w * l, h * t, w * (1 - r), h * (1 - b));

    canvas.drawRect(Offset.zero & size, Paint()..color = GranPalColors.mapBase);
    canvas.drawRect(
      inset(0.5989, 0.3611, 0.1813, 0.3796),
      Paint()..color = GranPalColors.mapPark,
    );
    final road = Paint()..color = GranPalColors.mapRoad;
    for (final rect in [
      inset(0, 0.2778, 0, 0.6759),
      inset(0, 0.6991, 0, 0.2546),
      inset(0.2198, 0, 0.7527, 0),
      inset(0.5192, 0, 0.4423, 0),
      inset(0.8599, 0, 0.1126, 0),
    ]) {
      canvas.drawRect(rect, road);
    }
  }

  @override
  bool shouldRepaint(_DrawnMapPainter oldDelegate) => false;
}

/// OpenStreetMap credit in the bottom corner, as its licence requires.
/// Smaller than our 14 dp caption so it does not cover the map.
///
/// Tapping it opens OpenStreetMap's copyright page, as their attribution
/// guidelines ask. The tap area reaches a little past the label so it is
/// easier to hit. Where the page cannot open (the web preview), a snackbar
/// gives its address instead.
class _Attribution extends StatelessWidget {
  const _Attribution();

  /// Finds the credit in tests.
  static const Key creditKey = ValueKey('granpal-map-attribution');

  Future<void> _openLicence(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (await MapLicence.open()) return;
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'Map data ${GranPalMapCard.attribution}. Licence: '
            '${MapLicence.readableAddress}',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomRight,
    child: Semantics(
      container: true,
      link: true,
      label: '${GranPalMapCard.attribution}, opens the map licence',
      onTap: () => _openLicence(context),
      excludeSemantics: true,
      child: GestureDetector(
        key: creditKey,
        behavior: HitTestBehavior.opaque,
        onTap: () => _openLicence(context),
        child: Padding(
          padding: const EdgeInsets.only(
            left: GranPalSpacing.space12,
            top: GranPalSpacing.space12,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: GranPalSpacing.space4,
              vertical: 2,
            ),
            color: GranPalColors.bgSurface.withValues(alpha: 0.8),
            child: Text(
              GranPalMapCard.attribution,
              style: GranPalTextStyles.caption.copyWith(
                fontSize: 11,
                height: 1.3,
                color: GranPalColors.textSecondary,
                decoration: TextDecoration.underline,
                decorationColor: GranPalColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Brings the interactive C2 map back to the location after panning.
class _RecentreButton extends StatelessWidget {
  const _RecentreButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Material(
    color: GranPalColors.bgSurface,
    shape: const CircleBorder(
      side: BorderSide(color: GranPalColors.borderSubtle),
    ),
    child: SizedBox.square(
      dimension: GranPalTapTarget.minOf(context),
      child: IconButton(
        onPressed: onPressed,
        tooltip: 'Centre on the location',
        icon: const Icon(Icons.my_location, color: GranPalColors.actionPrimary),
      ),
    ),
  );
}
