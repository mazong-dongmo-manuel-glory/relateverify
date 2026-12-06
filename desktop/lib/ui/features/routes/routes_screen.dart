import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../data/models/archive_map.dart';
import '../../../data/services/api_service.dart';
import '../../presentation/app_language.dart';
import '../../theme/app_theme.dart';

class RoutesScreen extends StatefulWidget {
  final Function(String placeName)? onExplorePlaceLinks;

  const RoutesScreen({super.key, this.onExplorePlaceLinks});

  @override
  State<RoutesScreen> createState() => _RoutesScreenState();
}

class _RoutesScreenState extends State<RoutesScreen>
    with SingleTickerProviderStateMixin {
  final ApiService _api = ApiService();
  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();
  late final AnimationController _pulseController;

  ArchiveMapData? _mapData;
  ArchiveMapPlace? _selectedPlace;
  bool _loading = true;
  String? _notice;

  /// Dataset shown on the map: 'all', 'trans-atlantic' or 'intra-american'.
  String _scope = 'all';
  double _year = 1784;
  double _zoom = 2.6;
  String _search = '';

  static const _mapHeight = 500.0;
  static const _crimson = Color(0xFFB13946);

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();
    _loadMapData();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _mapController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadMapData() async {
    setState(() {
      _loading = true;
      _notice = null;
    });
    try {
      final data = await _api.getArchiveMapData();
      if (!mounted) return;
      setState(() {
        _mapData = data;
        _loading = false;
        _notice = data.places.isEmpty
            ? tr(
                'No historical place is available in this database yet.',
                'Aucun lieu historique n’est encore disponible dans cette base.',
              )
            : null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _notice = tr(
          'The historical places are not available at the moment.',
          'Les lieux historiques ne sont pas disponibles pour le moment.',
        );
      });
    }
  }

  List<ArchiveMapPlace> get _searchResults {
    final places = _mapData?.places ?? const <ArchiveMapPlace>[];
    final term = _search.trim().toLowerCase();
    if (term.isEmpty) return const [];
    return places
        .where((place) => place.name.toLowerCase().contains(term))
        .take(8)
        .toList();
  }

  List<ArchiveMapRoute> get _visibleRoutes {
    final routes = _mapData?.routes ?? const <ArchiveMapRoute>[];
    final filtered = routes.where((route) {
      final withinPeriod = (route.year - _year).abs() <= 18;
      final inScope = _scope == 'all' || _scope == route.dataset;
      return withinPeriod && inScope;
    }).toList()..sort((a, b) => b.voyageCount.compareTo(a.voyageCount));
    return filtered.take(260).toList();
  }

  List<LatLng> _arcPoints(ArchiveMapRoute route) {
    final start = LatLng(route.originLat, route.originLon);
    final end = LatLng(route.destinationLat, route.destinationLon);
    var deltaLon = end.longitude - start.longitude;
    if (deltaLon.abs() > 180) deltaLon += deltaLon > 0 ? -360 : 360;
    final distance = math.sqrt(
      math.pow(end.latitude - start.latitude, 2) +
          math.pow(deltaLon * math.cos(start.latitude * math.pi / 180), 2),
    );
    final lift = (distance * 0.10).clamp(2.2, 13.0).toDouble();
    final points = <LatLng>[];
    for (var index = 0; index <= 28; index++) {
      final t = index / 28;
      final lat = start.latitude + (end.latitude - start.latitude) * t;
      final lon = start.longitude + deltaLon * t;
      // The bowed route and glow read as a raised path on the tilted map plane.
      final bow = math.sin(math.pi * t) * lift;
      points.add(LatLng(lat + bow, lon));
    }
    return points;
  }

  LatLng _pointAlong(ArchiveMapRoute route, double progress) {
    final points = _arcPoints(route);
    final index = (progress * (points.length - 1)).round().clamp(
      0,
      points.length - 1,
    );
    return points[index];
  }

  List<Marker> _portMarkers(List<ArchiveMapPlace> places) {
    final positioned = places.where((place) => place.hasCoordinates).toList();
    if (positioned.isEmpty) return const [];
    final zoom = _zoom.clamp(1, 12);
    final scale = 256 * math.pow(2, zoom);
    final cell = zoom < 4
        ? 76.0
        : zoom < 6
        ? 32.0
        : zoom < 8
        ? 13.0
        : 0.0;
    final grouped = <String, List<ArchiveMapPlace>>{};
    for (final place in positioned) {
      final lat = place.latitude!;
      final lon = place.longitude!;
      final x = (lon + 180) / 360 * scale;
      final sinLat = math.sin(lat * math.pi / 180).clamp(-0.9999, 0.9999);
      final y =
          (0.5 - math.log((1 + sinLat) / (1 - sinLat)) / (4 * math.pi)) * scale;
      final key = cell == 0
          ? '${lat.toStringAsFixed(4)}:${lon.toStringAsFixed(4)}'
          : '${(x / cell).floor()}:${(y / cell).floor()}';
      (grouped[key] ??= <ArchiveMapPlace>[]).add(place);
    }

    return grouped.values.map((group) {
      final latitude =
          group.map((p) => p.latitude!).reduce((a, b) => a + b) / group.length;
      final longitude =
          group.map((p) => p.longitude!).reduce((a, b) => a + b) / group.length;
      final selected = group.any((place) => place.id == _selectedPlace?.id);
      return Marker(
        point: LatLng(latitude, longitude),
        width: group.length > 1 ? 38 : 28,
        height: group.length > 1 ? 38 : 34,
        child: GestureDetector(
          onTap: () {
            if (group.length > 1 && !selected) {
              _mapController.move(
                LatLng(latitude, longitude),
                (_zoom + 2).clamp(1, 12).toDouble(),
              );
              return;
            }
            _selectPlace(group.first);
          },
          child: group.length > 1
              ? _ClusterMarker(count: group.length, selected: selected)
              : _PortMarker(selected: selected, count: group.first.voyageCount),
        ),
      );
    }).toList();
  }

  List<Marker> _animatedMarkers(List<ArchiveMapRoute> routes) {
    final samples = routes.take(22).toList();
    return samples.map((route) {
      final shifted =
          (_pulseController.value + (route.id.hashCode.abs() % 100) / 100)
              .remainder(1.0);
      final point = _pointAlong(route, shifted);
      return Marker(
        point: point,
        width: 19,
        height: 19,
        child: IgnorePointer(
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFFFFD28C).withValues(alpha: 0.75),
              boxShadow: [
                BoxShadow(
                  color: _crimson.withValues(alpha: 0.5),
                  blurRadius: 13,
                  spreadRadius: 4,
                ),
              ],
            ),
            child: const Center(
              child: SizedBox.square(
                dimension: 5,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }).toList();
  }

  void _selectPlace(ArchiveMapPlace place) {
    setState(() {
      _selectedPlace = place;
      _searchController.text = place.name;
      _search = place.name;
    });
    if (place.hasCoordinates) {
      _mapController.move(
        LatLng(place.latitude!, place.longitude!),
        math.max(5.5, _zoom).toDouble(),
      );
    }
  }

  String _datasetLabel(String value) {
    switch (value) {
      case 'trans-atlantic':
        return tr('Trans-Atlantic', 'Transatlantique');
      case 'intra-american':
        return tr('Intra-American', 'Intra-américain');
      case 'african-origins-legacy':
        return 'African Origins';
      default:
        return tr('Historical archive', 'Archive historique');
    }
  }

  String _sourceFieldLabel(String value) {
    switch (value) {
      case "Imputed principal place of captive purchase":
        return tr(
          'Principal place of purchase (imputed)',
          'Lieu d’achat principal indiqué',
        );
      case 'Imputed principal port of captive disembarkation':
        return tr(
          'Principal port of disembarkation (imputed)',
          'Port principal de débarquement indiqué',
        );
      case "Imputed Place where vessel's voyage began":
        return tr(
          'Place where the voyage began (imputed)',
          'Lieu de départ du navire indiqué',
        );
      case 'Place where vessel’s voyage ended':
      case "Place where vessel's voyage ended":
        return tr(
          'Place where the voyage ended',
          'Lieu d’arrivée du navire indiqué',
        );
      case 'majbuypt':
        return tr(
          'Place of purchase as transcribed in the register',
          'Lieu de capture transcrit dans le registre',
        );
      case 'majselpt':
        return tr(
          'Place of disembarkation as transcribed in the register',
          'Lieu de débarquement transcrit dans le registre',
        );
      default:
        return value.replaceAll('_', ' ');
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _mapData;
    final routes = _visibleRoutes;
    final mapPlaces = data?.places ?? const <ArchiveMapPlace>[];
    final locatedCount = mapPlaces
        .where((place) => place.hasCoordinates)
        .length;
    final searchResults = _searchResults;
    return Scaffold(
      backgroundColor: AppTheme.whiteBg,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                'Historical places and routes',
                'Lieux et parcours historiques',
              ),
              style: const TextStyle(
                fontFamily: 'serif',
                fontSize: 21,
                fontWeight: FontWeight.w600,
                color: AppTheme.inkPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              tr(
                'Ports, people and vessels as recorded in the surviving registers · 1514–1887',
                'Ports, personnes et navires selon les registres conservés · 1514–1887',
              ),
              style: const TextStyle(
                fontSize: 11,
                color: AppTheme.inkSecondary,
              ),
            ),
            const SizedBox(height: 12),
            if (_notice != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF7ED),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _notice!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF9A3412),
                  ),
                ),
              ),
            Row(
              children: [
                _metric(
                  tr('Places cited', 'Lieux cités'),
                  '${mapPlaces.length}',
                  Icons.place_outlined,
                ),
                const SizedBox(width: 8),
                _metric(
                  tr('Located positions', 'Positions localisées'),
                  '$locatedCount',
                  Icons.my_location,
                ),
                const SizedBox(width: 8),
                _metric(
                  tr('Visible routes', 'Parcours visibles'),
                  '${routes.length}',
                  Icons.route,
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 32,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children:
                    [
                      ('all', tr('All routes', 'Tous les parcours')),
                      (
                        'trans-atlantic',
                        tr('Trans-Atlantic', 'Transatlantiques'),
                      ),
                      (
                        'intra-american',
                        tr('Intra-American', 'Intra-américains'),
                      ),
                    ].map((scope) {
                      final (id, label) = scope;
                      final selected = _scope == id;
                      return Padding(
                        padding: const EdgeInsets.only(right: 7),
                        child: ChoiceChip(
                          label: Text(
                            label,
                            style: TextStyle(
                              fontSize: 10,
                              color: selected
                                  ? Colors.white
                                  : AppTheme.inkSecondary,
                            ),
                          ),
                          selected: selected,
                          onSelected: (_) => setState(() => _scope = id),
                          selectedColor: _crimson,
                          backgroundColor: AppTheme.whiteBg,
                          side: BorderSide(
                            color: selected ? _crimson : AppTheme.borderCol,
                          ),
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                        ),
                      );
                    }).toList(),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              height: _mapHeight,
              decoration: BoxDecoration(
                color: const Color(0xFF0A111B),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF223247)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.13),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.00065)
                        ..rotateX(0.10),
                      child: FlutterMap(
                        mapController: _mapController,
                        options: MapOptions(
                          initialCenter: const LatLng(5, -27),
                          initialZoom: 2.6,
                          minZoom: 1.2,
                          maxZoom: 12,
                          onPositionChanged: (camera, hasGesture) {
                            if ((camera.zoom - _zoom).abs() >= 0.45) {
                              setState(() => _zoom = camera.zoom);
                            }
                          },
                        ),
                        children: [
                          TileLayer(
                            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName: 'org.relateverify.desktop',
                            maxZoom: 18,
                          ),
                          PolylineLayer(
                            polylines: [
                              for (final route in routes) ...[
                                Polyline(
                                  points: _arcPoints(route),
                                  strokeWidth: 6,
                                  color: _crimson.withValues(alpha: 0.16),
                                  strokeCap: StrokeCap.round,
                                  strokeJoin: StrokeJoin.round,
                                ),
                                Polyline(
                                  points: _arcPoints(route),
                                  strokeWidth: route.voyageCount > 1
                                      ? 2.3
                                      : 1.6,
                                  gradientColors: const [
                                    Color(0xFFEEA15D),
                                    Color(0xFFB13946),
                                  ],
                                  strokeCap: StrokeCap.round,
                                  strokeJoin: StrokeJoin.round,
                                ),
                              ],
                            ],
                          ),
                          MarkerLayer(markers: _portMarkers(mapPlaces)),
                          AnimatedBuilder(
                            animation: _pulseController,
                            builder: (context, child) =>
                                MarkerLayer(markers: _animatedMarkers(routes)),
                          ),
                          RichAttributionWidget(
                            alignment: AttributionAlignment.bottomRight,
                            attributions: const [
                              TextSourceAttribution(
                                'OpenStreetMap contributors',
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 12,
                    left: 12,
                    child: SizedBox(
                      width: 330,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Material(
                            color: const Color(0xF2121D2A),
                            borderRadius: BorderRadius.circular(10),
                            child: TextField(
                              controller: _searchController,
                              onChanged: (value) =>
                                  setState(() => _search = value),
                              onSubmitted: (_) {
                                if (searchResults.isNotEmpty) {
                                  _selectPlace(searchResults.first);
                                }
                              },
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.white,
                              ),
                              decoration: InputDecoration(
                                prefixIcon: const Icon(
                                  Icons.search,
                                  color: Color(0xFFE0B97C),
                                  size: 17,
                                ),
                                hintText: tr(
                                  'Search for a port or a place…',
                                  'Rechercher un port ou un lieu cité…',
                                ),
                                hintStyle: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFFADB9C6),
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide.none,
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 9,
                                ),
                                isDense: true,
                              ),
                            ),
                          ),
                          if (searchResults.isNotEmpty &&
                              _selectedPlace?.name != _search)
                            Container(
                              margin: const EdgeInsets.only(top: 4),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(9),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black26,
                                    blurRadius: 8,
                                  ),
                                ],
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: searchResults
                                    .map(
                                      (place) => ListTile(
                                        dense: true,
                                        leading: Icon(
                                          place.hasCoordinates
                                              ? Icons.location_on_outlined
                                              : Icons.location_searching,
                                          color: _crimson,
                                          size: 17,
                                        ),
                                        title: Text(
                                          place.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                        subtitle: Text(
                                          tr(
                                            '${_datasetLabel(place.dataset)} · ${place.voyageCount} voyages · ${place.personCount} people',
                                            '${_datasetLabel(place.dataset)} · ${place.voyageCount} voyages · ${place.personCount} personnes',
                                          ),
                                          style: const TextStyle(fontSize: 9),
                                        ),
                                        onTap: () => _selectPlace(place),
                                      ),
                                    )
                                    .toList(),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 12,
                    right: 12,
                    child: Column(
                      children: [
                        _mapButton(
                          Icons.add,
                          tr('Zoom in', 'Agrandir'),
                          () => _mapController.move(
                            _mapController.camera.center,
                            (_zoom + 1).clamp(1, 12).toDouble(),
                          ),
                        ),
                        const SizedBox(height: 5),
                        _mapButton(
                          Icons.remove,
                          tr('Zoom out', 'Réduire'),
                          () => _mapController.move(
                            _mapController.camera.center,
                            (_zoom - 1).clamp(1, 12).toDouble(),
                          ),
                        ),
                        const SizedBox(height: 5),
                        _mapButton(
                          Icons.public,
                          tr(
                            'Recentre on the Atlantic',
                            'Recentrer sur l’Atlantique',
                          ),
                          () => _mapController.move(const LatLng(5, -27), 2.6),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    bottom: 12,
                    left: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xE9121D2A),
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: const Color(0xFF405267)),
                      ),
                      child: Text(
                        tr(
                          '${_year.round()} · ${routes.length} routes · ${_formatNumber(locatedCount)} located places',
                          '${_year.round()} · ${routes.length} parcours · ${_formatNumber(locatedCount)} lieux localisés',
                        ),
                        style: const TextStyle(
                          fontSize: 10,
                          color: Color(0xFFE7EDF4),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  if (_loading)
                    const Positioned.fill(
                      child: ColoredBox(
                        color: Color(0x660A111B),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: Color(0xFFE0B97C),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Text(
                  '1514',
                  style: TextStyle(fontSize: 9, color: AppTheme.inkMuted),
                ),
                Expanded(
                  child: Slider(
                    value: _year.clamp(1514, 1887).toDouble(),
                    min: 1514,
                    max: 1887,
                    divisions: 373,
                    activeColor: _crimson,
                    onChanged: (value) => setState(() => _year = value),
                  ),
                ),
                const Text(
                  '1887',
                  style: TextStyle(fontSize: 9, color: AppTheme.inkMuted),
                ),
              ],
            ),
            Text(
              tr(
                'Routes shown within a 36-year window around ${_year.round()}. The curves mark documented routes; their shape measures neither exact distance nor duration.',
                'Parcours affichés dans une fenêtre de 36 ans autour de ${_year.round()}. Les courbes signalent les routes documentées; leur relief visuel ne mesure ni distance exacte ni durée.',
              ),
              style: const TextStyle(
                fontSize: 10,
                color: AppTheme.inkSecondary,
              ),
            ),
            if (_selectedPlace != null) ...[
              const SizedBox(height: 12),
              _placeDetails(_selectedPlace!),
            ],
            const SizedBox(height: 12),
            _locationList(mapPlaces),
          ],
        ),
      ),
    );
  }

  Widget _placeDetails(ArchiveMapPlace place) {
    final position = place.hasCoordinates
        ? '${place.latitude!.toStringAsFixed(4)}, ${place.longitude!.toStringAsFixed(4)}'
        : tr(
            'Position not located in the ports directory',
            'Position non localisée dans le répertoire de ports',
          );
    final range = place.yearMin > 0
        ? '${place.yearMin}–${place.yearMax}'
        : tr('Dates not specified', 'Dates non précisées');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppTheme.borderCol),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.location_on_outlined, color: _crimson, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  place.name,
                  style: const TextStyle(
                    fontFamily: 'serif',
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.inkPrimary,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => setState(() => _selectedPlace = null),
                icon: const Icon(Icons.close, size: 18),
                tooltip: tr('Close', 'Fermer'),
              ),
            ],
          ),
          Text(
            '${_datasetLabel(place.dataset)} · ${_sourceFieldLabel(place.sourceField)}',
            style: const TextStyle(fontSize: 10, color: AppTheme.inkSecondary),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 18,
            runSpacing: 8,
            children: [
              _detailMetric('Position', position),
              _detailMetric(
                tr('Linked voyages', 'Voyages liés'),
                '${place.voyageCount}',
              ),
              _detailMetric(
                tr('Linked people', 'Personnes reliées'),
                '${place.personCount}',
              ),
              _detailMetric(
                tr('Vessel mentions', 'Mentions de navires'),
                '${place.vesselMentions}',
              ),
              _detailMetric(tr('Period observed', 'Période observée'), range),
            ],
          ),
          if (place.coordinateBasis.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              tr(
                'Coordinates matched from the SlaveVoyages directory: ${place.coordinateBasis}.',
                'Coordonnées rapprochées du répertoire SlaveVoyages : ${place.coordinateBasis}.',
              ),
              style: const TextStyle(fontSize: 9.5, color: AppTheme.inkMuted),
            ),
          ],
          if (place.personExamples.isNotEmpty)
            _exampleRow(tr('People', 'Personnes'), place.personExamples),
          if (place.vesselExamples.isNotEmpty)
            _exampleRow(
              tr('Vessels cited', 'Navires cités'),
              place.vesselExamples,
            ),
          if (place.voyageExamples.isNotEmpty)
            _exampleRow('Voyages', place.voyageExamples),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              onPressed: widget.onExplorePlaceLinks == null
                  ? null
                  : () => widget.onExplorePlaceLinks!(place.name),
              icon: const Icon(Icons.hub_outlined, size: 16),
              label: Text(
                tr(
                  'Explore the links around this place',
                  'Explorer les liens autour de ce lieu',
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: _crimson,
                visualDensity: VisualDensity.compact,
                textStyle: const TextStyle(fontSize: 10),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _locationList(List<ArchiveMapPlace> places) {
    final filtered = _search.trim().isEmpty
        ? places
        : places
              .where(
                (place) => place.name.toLowerCase().contains(
                  _search.trim().toLowerCase(),
                ),
              )
              .toList();
    final sorted = [...filtered]
      ..sort((a, b) => b.voyageCount.compareTo(a.voyageCount));
    final visible = sorted.take(12).toList();
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderCol),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(13, 12, 13, 7),
            child: Row(
              children: [
                const Icon(
                  Icons.account_tree_outlined,
                  size: 17,
                  color: _crimson,
                ),
                const SizedBox(width: 7),
                Text(
                  tr(
                    'Places cited in the archives · ${filtered.length}',
                    'Lieux cités dans les archives · ${filtered.length}',
                  ),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.inkPrimary,
                  ),
                ),
              ],
            ),
          ),
          for (final place in visible)
            Material(
              color: Colors.transparent,
              child: ListTile(
                dense: true,
                leading: Icon(
                  place.hasCoordinates
                      ? Icons.location_on_outlined
                      : Icons.location_searching,
                  size: 17,
                  color: place.hasCoordinates ? _crimson : AppTheme.inkMuted,
                ),
                title: Text(place.name, style: const TextStyle(fontSize: 11)),
                subtitle: Text(
                  tr(
                    '${_datasetLabel(place.dataset)} · ${place.voyageCount} voyages · ${place.personCount} people · ${place.hasCoordinates ? 'position known' : 'position not located'}',
                    '${_datasetLabel(place.dataset)} · ${place.voyageCount} voyages · ${place.personCount} personnes · ${place.hasCoordinates ? 'position connue' : 'position non localisée'}',
                  ),
                  style: const TextStyle(fontSize: 9),
                ),
                trailing: const Icon(Icons.chevron_right, size: 17),
                onTap: () => _selectPlace(place),
              ),
            ),
          if (filtered.length > visible.length)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: Text(
                tr(
                  'Showing the first ${visible.length} places; use the search to find any of the ${filtered.length} places.',
                  'Affichage des ${visible.length} premiers lieux; utilisez la recherche pour retrouver chacun des ${filtered.length} lieux.',
                ),
                style: const TextStyle(fontSize: 9, color: AppTheme.inkMuted),
              ),
            ),
        ],
      ),
    );
  }

  Widget _metric(String title, String value, IconData icon) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: AppTheme.whiteBg,
        border: Border.all(color: AppTheme.borderCol),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icon, size: 15, color: _crimson),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.inkPrimary,
                  ),
                ),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 8,
                    color: AppTheme.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _detailMetric(String label, String value) => SizedBox(
    width: 165,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 9, color: AppTheme.inkMuted),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppTheme.inkPrimary,
          ),
        ),
      ],
    ),
  );

  Widget _exampleRow(String label, List<String> values) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Wrap(
      spacing: 5,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          '$label${tr(':', ' :')}',
          style: const TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w700,
            color: AppTheme.inkSecondary,
          ),
        ),
        ...values.map(
          (value) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFFF6F2EA),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              value,
              style: const TextStyle(fontSize: 9, color: AppTheme.inkPrimary),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _mapButton(IconData icon, String tooltip, VoidCallback onTap) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 1),
        child: Tooltip(
          message: tooltip,
          child: Material(
            color: const Color(0xEE162230),
            shape: const CircleBorder(),
            child: InkWell(
              onTap: onTap,
              customBorder: const CircleBorder(),
              child: SizedBox(
                width: 34,
                height: 34,
                child: Icon(icon, size: 17, color: const Color(0xFFE8EDF2)),
              ),
            ),
          ),
        ),
      );

  String _formatNumber(int value) => value.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (match) => '${match[1]}${tr(',', ' ')}',
  );
}

class _PortMarker extends StatelessWidget {
  final bool selected;
  final int count;
  const _PortMarker({required this.selected, required this.count});

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    children: [
      if (selected)
        Container(
          width: 27,
          height: 27,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0x33B13946),
            boxShadow: const [
              BoxShadow(
                color: Color(0x66B13946),
                blurRadius: 13,
                spreadRadius: 4,
              ),
            ],
          ),
        ),
      Icon(
        Icons.location_on,
        size: selected ? 24 : 20,
        color: selected ? const Color(0xFFC2434F) : const Color(0xFF5E7287),
        shadows: const [Shadow(color: Colors.white, blurRadius: 3)],
      ),
    ],
  );
}

class _ClusterMarker extends StatelessWidget {
  final int count;
  final bool selected;
  const _ClusterMarker({required this.count, required this.selected});

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: selected ? const Color(0xFFB13946) : const Color(0xDD273B51),
      border: Border.all(color: Colors.white, width: 1.5),
      boxShadow: const [
        BoxShadow(color: Color(0x66202F42), blurRadius: 8, spreadRadius: 2),
      ],
    ),
    alignment: Alignment.center,
    child: Text(
      '$count',
      style: const TextStyle(
        fontSize: 9,
        color: Colors.white,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
