import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import '../models/bento_node.dart';
import '../providers/bento_canvas_provider.dart';
import '../services/location_service.dart';
import '../theme/rochy_theme.dart';
import '../views/story_detail_view.dart';
import 'editorial_image.dart';
import 'editors/node_editor_sheet.dart';
import 'map_location_picker_sheet.dart';
import 'google_maps_button.dart';
import 'open_street_map_layers.dart';

/// Mapa interactivo OpenStreetMap con GPS, lugares y pines georreferenciados.
class RochyRealMapTab extends ConsumerStatefulWidget {
  const RochyRealMapTab({super.key});

  @override
  ConsumerState<RochyRealMapTab> createState() => _RochyRealMapTabState();
}

class _RochyRealMapTabState extends ConsumerState<RochyRealMapTab> {
  static const _fallbackCenter = LatLng(10.4242, -75.5508);

  late final MapController _mapController;
  late final PageController _cardPageController;
  late final TextEditingController _searchCtrl;
  Timer? _searchDebounce;
  int _searchGeneration = 0;
  int _pointGeneration = 0;

  String? _selectedNodeId;
  String? _pendingFocusNodeId;
  bool _mapReady = false;
  LatLng? _myGpsPoint;
  bool _isLocating = false;
  bool _showTravelRoute = false;
  bool _photoPinsMode = false;

  // Pin temporal cuando el usuario busca o toca cualquier rincón del mapa.
  LatLng? _droppedPoint;
  String _droppedName = '';
  String _droppedSubtitle = '';
  bool _isResolvingDrop = false;

  // Buscador de lugares reales.
  bool _isSearching = false;
  bool _hasCompletedSearch = false;
  List<PlaceSearchResult> _searchResults = const <PlaceSearchResult>[];

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    _cardPageController = PageController(viewportFraction: 0.86);
    _searchCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _mapController.dispose();
    _cardPageController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String raw) {
    _searchDebounce?.cancel();
    final generation = ++_searchGeneration;
    final q = raw.trim();
    if (q.length < 2) {
      setState(() {
        _searchResults = const <PlaceSearchResult>[];
        _isSearching = false;
        _hasCompletedSearch = false;
      });
      return;
    }
    setState(() {
      _isSearching = true;
      _hasCompletedSearch = false;
    });
    _searchDebounce = Timer(const Duration(milliseconds: 450), () async {
      final hits = await ref.read(locationServiceProvider).searchPlaces(q);
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _searchResults = hits;
        _isSearching = false;
        _hasCompletedSearch = true;
      });
    });
  }

  Future<void> _onSearchSubmit(String raw) async {
    _searchDebounce?.cancel();
    final generation = ++_searchGeneration;
    final q = raw.trim();
    if (q.length < 2) return;
    setState(() {
      _isSearching = true;
      _hasCompletedSearch = false;
    });
    final hits = await ref.read(locationServiceProvider).searchPlaces(q);
    if (!mounted || generation != _searchGeneration) return;
    setState(() {
      _searchResults = hits;
      _isSearching = false;
      _hasCompletedSearch = true;
    });
    if (hits.isNotEmpty) {
      _selectSearchResult(hits.first);
    }
  }

  void _moveMap(LatLng target, double zoom) {
    if (!_mapReady) return;
    _mapController.move(target, zoom);
  }

  void _selectSearchResult(PlaceSearchResult hit) {
    _searchDebounce?.cancel();
    _searchGeneration++;
    _pointGeneration++;
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    final target = LatLng(hit.latitude, hit.longitude);
    setState(() {
      _droppedPoint = target;
      _droppedName = hit.shortName;
      _droppedSubtitle = hit.subtitle;
      _searchResults = const <PlaceSearchResult>[];
      _isSearching = false;
      _isResolvingDrop = false;
    });
    _moveMap(target, 16.0);
  }

  Future<void> _onMapTap(LatLng point) async {
    final generation = ++_pointGeneration;
    _searchDebounce?.cancel();
    _searchGeneration++;
    HapticFeedback.lightImpact();
    FocusScope.of(context).unfocus();
    setState(() {
      _droppedPoint = point;
      _droppedName = 'Identificando lugar…';
      _droppedSubtitle = LocationService.formatCoordinates(
        point.latitude,
        point.longitude,
      );
      _isSearching = false;
      _isResolvingDrop = true;
      _searchResults = const <PlaceSearchResult>[];
    });
    final resolved = await ref
        .read(locationServiceProvider)
        .reverseGeocode(point.latitude, point.longitude);
    if (!mounted || generation != _pointGeneration) return;
    setState(() {
      _isResolvingDrop = false;
      if (resolved != null) {
        _droppedName = resolved.shortName;
        _droppedSubtitle = resolved.subtitle.isNotEmpty
            ? resolved.subtitle
            : LocationService.formatCoordinates(
                point.latitude,
                point.longitude,
              );
      } else {
        _droppedName = 'Rincón en el mapa';
      }
    });
  }

  Future<void> _goToMyGps() async {
    HapticFeedback.mediumImpact();
    final generation = ++_pointGeneration;
    setState(() => _isLocating = true);
    final res = await ref.read(locationServiceProvider).getCurrentLocation();
    if (!mounted) return;
    setState(() => _isLocating = false);
    if (generation != _pointGeneration) return;

    if (!res.isSuccess) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.errorMessage ?? 'No se pudo obtener el GPS.'),
        ),
      );
      return;
    }

    final point = LatLng(res.latitude!, res.longitude!);
    setState(() {
      _isResolvingDrop = false;
      _myGpsPoint = point;
      _droppedPoint = point;
      _droppedName = res.placeName ?? 'Mi ubicación actual';
      _droppedSubtitle = res.subtitle ??
          LocationService.formatCoordinates(point.latitude, point.longitude);
    });
    _moveMap(point, 16.0);
  }

  void _fitAllNodes(List<BentoNode> geoNodes) {
    HapticFeedback.selectionClick();
    if (!_mapReady) return;
    final pts = <LatLng>[
      for (final n in geoNodes)
        if (n.mapCoordinates != null)
          LatLng(n.mapCoordinates!.lat, n.mapCoordinates!.lng),
      if (_myGpsPoint != null) _myGpsPoint!,
    ];
    if (pts.isEmpty) {
      _moveMap(_fallbackCenter, 15.0);
      return;
    }
    if (pts.length == 1) {
      _moveMap(pts.first, 15.8);
      return;
    }
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final bottomClearance = math.max(bottomInset, 76.0) + 12.0;
    final bounds = LatLngBounds.fromPoints(pts);
    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: bounds,
        padding: EdgeInsets.fromLTRB(54, 128, 54, bottomClearance + 220),
      ),
    );
  }

  void _focusGeoNode(BentoNode node, int carouselIndex) {
    _pointGeneration++;
    final coords = node.mapCoordinates;
    if (coords == null) return;
    HapticFeedback.selectionClick();
    setState(() {
      _selectedNodeId = node.id;
      _droppedPoint = null;
    });
    if (!_mapReady) {
      _pendingFocusNodeId = node.id;
    } else {
      _pendingFocusNodeId = null;
      _moveMap(LatLng(coords.lat, coords.lng), 16.2);
    }
    if (_cardPageController.hasClients && carouselIndex >= 0) {
      _cardPageController.animateToPage(
        carouselIndex,
        duration: const Duration(milliseconds: 340),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _saveDroppedPointAsPin(RochyThemeData theme) async {
    if (ref.read(bentoCanvasProvider).isActiveNotebookReadOnly) return;
    final point = _droppedPoint;
    if (point == null) return;
    final cleanName =
        _droppedName.isEmpty || _droppedName == 'Identificando lugar…'
            ? 'Rincón especial'
            : _droppedName;

    await showNodeEditorSheet(
      context,
      ref,
      type: BentoNodeType.locationPin,
      initialLocation: PickedMapLocation(
        latitude: point.latitude,
        longitude: point.longitude,
        placeName: cleanName,
        coordinatesLabel: LocationService.formatCoordinates(
          point.latitude,
          point.longitude,
        ),
      ),
    );
    if (mounted) {
      setState(() => _droppedPoint = null);
    }
  }

  Future<void> _assignDroppedPointToMemory(RochyThemeData theme) async {
    if (ref.read(bentoCanvasProvider).isActiveNotebookReadOnly) return;
    final point = _droppedPoint;
    if (point == null) return;
    final cleanName =
        _droppedName.isEmpty || _droppedName == 'Identificando lugar…'
            ? 'Lugar especial'
            : _droppedName;
    final coordsLabel = LocationService.formatCoordinates(
      point.latitude,
      point.longitude,
    );

    final currentCanvas = ref.read(bentoCanvasProvider);
    final candidates = currentCanvas.nodes
        .where(
          (n) =>
              !currentCanvas.isHiddenSurpriseForViewer(n) &&
              (n.payload is LocationPinPayload ||
                  n.payload is PhotoHeroPayload ||
                  n.payload is VideoMemoryPayload ||
                  n.payload is PlanTicketPayload),
        )
        .toList()
      ..sort((a, b) {
        final aHas = a.mapCoordinates != null ? 1 : 0;
        final bHas = b.mapCoordinates != null ? 1 : 0;
        return aHas.compareTo(bHas);
      });

    if (candidates.isEmpty) {
      await _saveDroppedPointAsPin(theme);
      return;
    }

    final selected = await showModalBottomSheet<BentoNode>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.72,
          ),
          decoration: BoxDecoration(
            color: theme.ivorySurface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.borderTint,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '¿Qué recuerdo pasó aquí?',
                      style: RochyTypography.cardSerifTitle(
                        theme.inkPrimary,
                        fontSize: 19,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      cleanName,
                      maxLines: 2,
                      softWrap: true,
                      overflow: TextOverflow.ellipsis,
                      style: RochyTypography.metadata(
                        theme.brandAccent,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 22),
                  itemCount: candidates.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final node = candidates[idx];
                    final hasLoc = node.mapCoordinates != null;
                    return InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => Navigator.of(sheetContext).pop(node),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: theme.canvasBackground,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: theme.borderTint),
                        ),
                        child: Row(
                          children: <Widget>[
                            Icon(
                              hasLoc
                                  ? Icons.edit_location_alt_rounded
                                  : Icons.add_location_alt_rounded,
                              color: hasLoc ? theme.sage : theme.terracotta,
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    node.displayTitle,
                                    maxLines: 2,
                                    softWrap: true,
                                    overflow: TextOverflow.ellipsis,
                                    style: RochyTypography.sansTitle(
                                      theme.inkPrimary,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  Text(
                                    hasLoc
                                        ? 'Reemplazar lugar (${node.mapPlaceTitle})'
                                        : '${node.type.displayName} · Sin ubicación aún',
                                    maxLines: 2,
                                    softWrap: true,
                                    overflow: TextOverflow.ellipsis,
                                    style: RochyTypography.metadata(
                                      theme.inkSecondary,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );

    if (selected == null || !mounted) return;
    final p = selected.payload;
    final BentoPayload? nextPayload = switch (p) {
      final LocationPinPayload lp => lp.copyWith(
          placeName: cleanName,
          coordinatesLabel: coordsLabel,
          latitude: point.latitude,
          longitude: point.longitude,
        ),
      final PhotoHeroPayload ph => ph.copyWith(
          locationLabel: cleanName,
          latitude: point.latitude,
          longitude: point.longitude,
        ),
      final VideoMemoryPayload vm => vm.copyWith(
          locationLabel: cleanName,
          latitude: point.latitude,
          longitude: point.longitude,
        ),
      final PlanTicketPayload pt => pt.copyWith(
          placeLabel: cleanName,
          latitude: point.latitude,
          longitude: point.longitude,
        ),
      _ => null,
    };

    if (nextPayload == null) return;
    ref.read(bentoCanvasProvider.notifier).updateNode(
          selected.copyWith(payload: nextPayload),
        );
    setState(() {
      _selectedNodeId = selected.id;
      _droppedPoint = null;
    });
    _moveMap(point, 16.0);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
            'Ubicación "$cleanName" asignada a "${selected.displayTitle}".'),
      ),
    );
  }

  Future<void> _assignRealLocationToUnplaced(
    BentoNode node,
    RochyThemeData theme,
  ) async {
    final picked = await MapLocationPickerSheet.show(
      context,
      theme: theme,
      initialPlaceName: node.mapPlaceTitle,
    );
    if (picked == null || !mounted) return;

    final current = node.payload;
    if (current is LocationPinPayload) {
      final updated = node.copyWith(
        payload: current.copyWith(
          placeName: picked.placeName,
          coordinatesLabel: picked.coordinatesLabel,
          latitude: picked.latitude,
          longitude: picked.longitude,
        ),
      );
      ref.read(bentoCanvasProvider.notifier).updateNode(updated);
      _moveMap(LatLng(picked.latitude, picked.longitude), 16.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canvas = ref.watch(bentoCanvasProvider);
    final theme = ref.watch(activeRochyThemeProvider);

    final geoNodes = canvas.nodes
        .where((n) =>
            n.mapCoordinates != null && !canvas.isHiddenSurpriseForViewer(n))
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    final unplacedPins = canvas.nodes
        .where(
          (n) =>
              !canvas.isHiddenSurpriseForViewer(n) &&
              n.type == BentoNodeType.locationPin &&
              n.mapCoordinates == null,
        )
        .toList();

    // Limpiar selecciones/pines temporales si cambia el cuaderno activo.
    ref.listen<String>(
      bentoCanvasProvider.select((s) => s.activeNotebookId),
      (_, __) {
        _searchDebounce?.cancel();
        _searchGeneration++;
        _pointGeneration++;
        setState(() {
          _selectedNodeId = null;
          _pendingFocusNodeId = null;
          _droppedPoint = null;
          _isResolvingDrop = false;
          _searchResults = const <PlaceSearchResult>[];
          _isSearching = false;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final nextCanvas = ref.read(bentoCanvasProvider);
          final nextGeo = nextCanvas.nodes
              .where((n) =>
                  n.mapCoordinates != null &&
                  !nextCanvas.isHiddenSurpriseForViewer(n))
              .toList()
            ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
          final target = nextGeo.isNotEmpty
              ? LatLng(
                  nextGeo.first.mapCoordinates!.lat,
                  nextGeo.first.mapCoordinates!.lng,
                )
              : _fallbackCenter;
          _moveMap(target, 15.2);
        });
      },
    );

    // Escuchar saltos desde tarjetas ("Ver en Mapa").
    ref.listen<String?>(
      bentoCanvasProvider.select((s) => s.focusedMapNodeId),
      (_, nextId) {
        if (nextId == null) return;
        final idx = geoNodes.indexWhere((n) => n.id == nextId);
        if (idx != -1) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _focusGeoNode(geoNodes[idx], idx);
            ref.read(bentoCanvasProvider.notifier).clearFocusedMapNode();
          });
        } else {
          ref.read(bentoCanvasProvider.notifier).clearFocusedMapNode();
        }
      },
    );

    final initialCenter = geoNodes.isNotEmpty
        ? LatLng(
            geoNodes.first.mapCoordinates!.lat,
            geoNodes.first.mapCoordinates!.lng,
          )
        : _fallbackCenter;

    final hasSelected =
        _selectedNodeId != null && geoNodes.any((n) => n.id == _selectedNodeId);
    final activeId = hasSelected
        ? _selectedNodeId
        : (geoNodes.isNotEmpty ? geoNodes.first.id : null);

    // Espacio libre sobre la barra de navegación inferior flotante
    final dockInset = MediaQuery.paddingOf(context).bottom;
    final bottomClearance = math.max(dockInset, 76.0) + 12.0;
    final curvedRoutePoints = (_showTravelRoute && geoNodes.length >= 2)
        ? _buildCurvedRoutePoints(geoNodes)
        : const <LatLng>[];

    return Stack(
      children: <Widget>[
        // Mapa interactivo real a pantalla completa
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: initialCenter,
            initialZoom: 15.2,
            minZoom: 2.5,
            maxZoom: 18.5,
            onMapReady: () {
              _mapReady = true;
              final pending = _pendingFocusNodeId;
              _pendingFocusNodeId = null;
              if (pending != null) {
                final idx = geoNodes.indexWhere((n) => n.id == pending);
                if (idx != -1) {
                  _focusGeoNode(geoNodes[idx], idx);
                }
              }
            },
            onTap: (_, latLng) => _onMapTap(latLng),
          ),
          children: <Widget>[
            const OpenStreetMapTiles(),
            if (curvedRoutePoints.length >= 2)
              PolylineLayer(
                polylines: <Polyline>[
                  // Halo cálido exterior para dar profundidad sobre el mapa
                  Polyline(
                    points: curvedRoutePoints,
                    color: theme.terracotta.withValues(alpha: 0.16),
                    strokeWidth: 9.5,
                    strokeCap: StrokeCap.round,
                    strokeJoin: StrokeJoin.round,
                  ),
                  // Base marfil para separar limpiamente la ruta de las calles
                  Polyline(
                    points: curvedRoutePoints,
                    color: theme.ivorySurface.withValues(alpha: 0.86),
                    strokeWidth: 4.8,
                    strokeCap: StrokeCap.round,
                    strokeJoin: StrokeJoin.round,
                  ),
                  // Trazo punteado principal de la ruta
                  Polyline(
                    points: curvedRoutePoints,
                    color: theme.terracotta,
                    strokeWidth: 2.8,
                    strokeCap: StrokeCap.round,
                    pattern: StrokePattern.dashed(
                      segments: const <double>[9, 6],
                    ),
                  ),
                ],
              ),
            MarkerLayer(
              markers: <Marker>[
                for (var i = 0; i < geoNodes.length; i++)
                  _buildMemoryMarker(
                    node: geoNodes[i],
                    index: i,
                    isSelected: geoNodes[i].id == activeId,
                    theme: theme,
                  ),
                if (_myGpsPoint != null)
                  Marker(
                    point: _myGpsPoint!,
                    width: 34,
                    height: 34,
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF2B7DE9).withValues(alpha: 0.22),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: const Color(0xFF2B7DE9),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2.5),
                        ),
                      ),
                    ),
                  ),
                if (_droppedPoint != null)
                  Marker(
                    point: _droppedPoint!,
                    width: 48,
                    height: 48,
                    alignment: Alignment.topCenter,
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: theme.terracotta,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2.2),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.28),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.add_location_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),

        OpenStreetMapAttribution(
          bottom: bottomClearance +
              (_droppedPoint != null ? 156 : (geoNodes.isNotEmpty ? 202 : 2)),
        ),

        // Barra superior: buscador real + resultados + contador
        Positioned(
          top: 12,
          left: 16,
          right: 16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                decoration: BoxDecoration(
                  color: theme.ivorySurface.withValues(alpha: 0.96),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: theme.borderTint),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: TextField(
                  controller: _searchCtrl,
                  textInputAction: TextInputAction.search,
                  onChanged: _onSearchChanged,
                  onSubmitted: _onSearchSubmit,
                  style: RochyTypography.sansBody(
                    theme.inkPrimary,
                    fontSize: 13.5,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Buscar calle, café o ciudad real…',
                    hintStyle: RochyTypography.sansBody(
                      theme.inkSecondary.withValues(alpha: 0.72),
                      fontSize: 13.5,
                    ),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: theme.brandAccent,
                      size: 20,
                    ),
                    suffixIcon: _isSearching
                        ? Padding(
                            padding: const EdgeInsets.all(13),
                            child: SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: theme.brandAccent,
                              ),
                            ),
                          )
                        : (_searchCtrl.text.isNotEmpty
                            ? IconButton(
                                onPressed: () {
                                  _searchCtrl.clear();
                                  _onSearchChanged('');
                                },
                                icon: Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: theme.inkSecondary,
                                ),
                              )
                            : null),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                ),
              ),
              if (_searchResults.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  constraints: const BoxConstraints(maxHeight: 220),
                  decoration: BoxDecoration(
                    color: theme.ivorySurface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: theme.borderTint),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.14),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: _searchResults.length,
                    separatorBuilder: (_, __) =>
                        Divider(height: 1, color: theme.borderTint),
                    itemBuilder: (context, idx) {
                      final hit = _searchResults[idx];
                      return ListTile(
                        dense: true,
                        leading: Icon(
                          Icons.place_rounded,
                          color: theme.brandAccent,
                          size: 19,
                        ),
                        title: Text(
                          hit.shortName,
                          maxLines: 2,
                          softWrap: true,
                          overflow: TextOverflow.ellipsis,
                          style: RochyTypography.sansTitle(
                            theme.inkPrimary,
                            fontSize: 13.5,
                          ),
                        ),
                        subtitle: Text(
                          hit.subtitle.isNotEmpty
                              ? hit.subtitle
                              : hit.displayName,
                          maxLines: 2,
                          softWrap: true,
                          overflow: TextOverflow.ellipsis,
                          style: RochyTypography.metadata(
                            theme.inkSecondary,
                            fontSize: 11,
                          ),
                        ),
                        onTap: () => _selectSearchResult(hit),
                      );
                    },
                  ),
                )
              else if (_hasCompletedSearch &&
                  !_isSearching &&
                  _searchCtrl.text.trim().length >= 2)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: theme.ivorySurface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: theme.borderTint),
                  ),
                  child: Text(
                    'No encontramos "${_searchCtrl.text.trim()}". Prueba otra ciudad o toca el mapa.',
                    softWrap: true,
                    style: RochyTypography.metadata(
                      theme.inkSecondary,
                      fontSize: 12,
                    ),
                  ),
                )
              else ...<Widget>[
                const SizedBox(height: 8),
                () {
                  var totalKm = 0.0;
                  if (geoNodes.length >= 2) {
                    const dist = Distance();
                    for (var i = 1; i < geoNodes.length; i++) {
                      final prev = geoNodes[i - 1].mapCoordinates!;
                      final curr = geoNodes[i].mapCoordinates!;
                      totalKm += dist.as(
                        LengthUnit.Kilometer,
                        LatLng(prev.lat, prev.lng),
                        LatLng(curr.lat, curr.lng),
                      );
                    }
                  }
                  final kmLabel = totalKm >= 10
                      ? '${totalKm.round()} km'
                      : '${totalKm.toStringAsFixed(1)} km';
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        if (geoNodes.length >= 2) ...<Widget>[
                          _MapModePill(
                            icon: Icons.route_rounded,
                            label: _showTravelRoute
                                ? 'Ruta · $kmLabel'
                                : 'Ver ruta',
                            selected: _showTravelRoute,
                            theme: theme,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              final next = !_showTravelRoute;
                              setState(() => _showTravelRoute = next);
                              if (next) {
                                _fitAllNodes(geoNodes);
                              }
                            },
                          ),
                          const SizedBox(width: 8),
                        ],
                        if (geoNodes.isNotEmpty) ...<Widget>[
                          _MapModePill(
                            icon: Icons.photo_camera_rounded,
                            label: 'Fotos',
                            selected: _photoPinsMode,
                            theme: theme,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _photoPinsMode = !_photoPinsMode);
                            },
                          ),
                          const SizedBox(width: 8),
                        ],
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: theme.ivorySurface.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: theme.borderTint),
                          ),
                          child: Text(
                            geoNodes.isEmpty
                                ? 'Toca el mapa para fijar un lugar'
                                : '${geoNodes.length} lugares',
                            style: RochyTypography.metadata(
                              theme.inkPrimary,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (unplacedPins.isNotEmpty) ...<Widget>[
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () => _assignRealLocationToUnplaced(
                              unplacedPins.first,
                              theme,
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: theme.terracotta,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                'Ubicar "${unplacedPins.first.mapPlaceTitle}"',
                                style: RochyTypography.metadata(
                                  Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }(),
              ],
            ],
          ),
        ),

        // Controles flotantes a la derecha (Mi GPS + Ver todos)
        Positioned(
          right: 16,
          bottom: bottomClearance +
              (_droppedPoint != null
                  ? 168
                  : (geoNodes.isNotEmpty ? 208 : 12)),
          child: Column(
            children: <Widget>[
              _MapRoundAction(
                icon: Icons.fit_screen_rounded,
                tooltip: 'Ver todos',
                theme: theme,
                onTap: () => _fitAllNodes(geoNodes),
              ),
              const SizedBox(height: 10),
              _MapRoundAction(
                icon: Icons.my_location_rounded,
                tooltip: 'Mi GPS',
                theme: theme,
                isLoading: _isLocating,
                accentColor: theme.brandAccent,
                onTap: _isLocating ? () {} : _goToMyGps,
              ),
            ],
          ),
        ),

        // Banner rápido para guardar un punto tocado o buscado en el mapa
        if (_droppedPoint != null)
          Positioned(
            left: 16,
            right: 16,
            bottom: bottomClearance,
            child: Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: theme.ivorySurface,
                borderRadius: BorderRadius.circular(24),
                border:
                    Border.all(color: theme.brandAccent.withValues(alpha: 0.4)),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 22,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: theme.terracotta.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          Icons.add_location_alt_rounded,
                          color: theme.terracotta,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              _isResolvingDrop
                                  ? 'Identificando rincón…'
                                  : _droppedName,
                              maxLines: 2,
                              softWrap: true,
                              overflow: TextOverflow.ellipsis,
                              style: RochyTypography.cardSerifTitle(
                                theme.inkPrimary,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _droppedSubtitle,
                              maxLines: 2,
                              softWrap: true,
                              overflow: TextOverflow.ellipsis,
                              style: RochyTypography.metadata(
                                theme.inkSecondary,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          _pointGeneration++;
                          setState(() => _droppedPoint = null);
                        },
                        icon: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: theme.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      GoogleMapsButton(
                        latitude: _droppedPoint!.latitude,
                        longitude: _droppedPoint!.longitude,
                      ),
                      const Spacer(),
                      if (!canvas.isActiveNotebookReadOnly)
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: theme.brandAccent,
                            side: BorderSide(
                              color: theme.brandAccent.withValues(alpha: 0.45),
                            ),
                            shape: const StadiumBorder(),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                          ),
                          onPressed: _isResolvingDrop
                              ? null
                              : () => _assignDroppedPointToMemory(theme),
                          icon: const Icon(Icons.push_pin_rounded, size: 15),
                          label: const Text('Ahí fue…'),
                        ),
                      const SizedBox(width: 8),
                      if (!canvas.isActiveNotebookReadOnly)
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: theme.brandAccent,
                            foregroundColor: Colors.white,
                            shape: const StadiumBorder(),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                          ),
                          onPressed: _isResolvingDrop
                              ? null
                              : () => _saveDroppedPointAsPin(theme),
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text('Nuevo pin'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          )
        else if (geoNodes.isNotEmpty)
          // Carrusel inferior de lugares reales guardados
          Positioned(
            left: 0,
            right: 0,
            bottom: bottomClearance,
            height: 196,
            child: PageView.builder(
              controller: _cardPageController,
              itemCount: geoNodes.length,
              onPageChanged: (idx) {
                final node = geoNodes[idx];
                final coords = node.mapCoordinates;
                if (coords != null) {
                  setState(() => _selectedNodeId = node.id);
                  _moveMap(LatLng(coords.lat, coords.lng), 16.0);
                }
              },
              itemBuilder: (context, idx) {
                final node = geoNodes[idx];
                final coords = node.mapCoordinates!;
                final cover = node.mapCoverImage;
                final isSelected = node.id == activeId;

                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: GestureDetector(
                    onTap: () => _focusGeoNode(node, idx),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: theme.ivorySurface.withValues(alpha: 0.97),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color:
                              isSelected ? theme.brandAccent : theme.borderTint,
                          width: isSelected ? 1.6 : 1.0,
                        ),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.14),
                            blurRadius: 18,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Row(
                        children: <Widget>[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: SizedBox(
                              width: 78,
                              height: double.infinity,
                              child: cover.isNotEmpty
                                  ? EditorialImage(
                                      imageUrl: cover,
                                      fallbackScene:
                                          EditorialFallbackScene.handsSunday,
                                    )
                                  : Container(
                                      color: theme.sage.withValues(alpha: 0.18),
                                      child: Icon(
                                        Icons.location_on_rounded,
                                        color: theme.sage,
                                        size: 28,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  node.mapPlaceTitle,
                                  maxLines: 2,
                                  softWrap: true,
                                  overflow: TextOverflow.ellipsis,
                                  style: RochyTypography.cardSerifTitle(
                                    theme.inkPrimary,
                                    fontSize: 16.5,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  LocationService.formatCoordinates(
                                    coords.lat,
                                    coords.lng,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: RochyTypography.metadata(
                                    theme.brandAccent,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Expanded(
                                  child: Text(
                                    node.mapDescription,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: RochyTypography.sansBody(
                                      theme.inkSecondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                                Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: <Widget>[
                                    GoogleMapsButton(
                                        latitude: coords.lat,
                                        longitude: coords.lng),
                                    _MiniMapAction(
                                      label: 'Ver en lienzo',
                                      icon: Icons.grid_view_rounded,
                                      theme: theme,
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        final notifier = ref.read(
                                          bentoCanvasProvider.notifier,
                                        );
                                        notifier.setTabIndex(0);
                                        notifier.toggleNodeFocus(node.id);
                                      },
                                    ),
                                    const SizedBox(width: 8),
                                    if (node.type == BentoNodeType.photoHero)
                                      _MiniMapAction(
                                        label: 'Crónica',
                                        icon: Icons.auto_stories_rounded,
                                        theme: theme,
                                        onTap: () => Navigator.of(context).push(
                                          MaterialPageRoute<void>(
                                            builder: (_) => StoryDetailView(
                                                nodeId: node.id),
                                          ),
                                        ),
                                      )
                                    else if (!canvas.isActiveNotebookReadOnly)
                                      _MiniMapAction(
                                        label: 'Editar',
                                        icon: Icons.edit_rounded,
                                        theme: theme,
                                        onTap: () => showNodeEditorSheet(
                                          context,
                                          ref,
                                          type: node.type,
                                          existingNode: node,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  /// Construye arcos suaves (curvas Bézier cuadráticas) entre paradas
  /// consecutivas para que la ruta se vea fluida y orgánica sobre el mapa.
  List<LatLng> _buildCurvedRoutePoints(List<BentoNode> geoNodes) {
    final result = <LatLng>[];
    if (geoNodes.length < 2) return result;
    const stepsPerLeg = 18;
    for (var i = 0; i < geoNodes.length - 1; i++) {
      final a = geoNodes[i].mapCoordinates!;
      final b = geoNodes[i + 1].mapCoordinates!;
      final dLat = b.lat - a.lat;
      final dLng = b.lng - a.lng;
      final legLength = math.sqrt(dLat * dLat + dLng * dLng);

      if (legLength < 1e-6) {
        if (result.isEmpty) result.add(LatLng(a.lat, a.lng));
        continue;
      }

      // Alternar levemente el lado de la curvatura entre tramos consecutivos.
      final side = i.isEven ? 1.0 : -1.0;
      final curveHeight = (legLength * 0.22).clamp(0.0, 2.8);
      final nx = -dLng / legLength;
      final ny = dLat / legLength;
      final ctrlLat = (a.lat + b.lat) * 0.5 + nx * curveHeight * side;
      final ctrlLng = (a.lng + b.lng) * 0.5 + ny * curveHeight * side;

      final startStep = i == 0 ? 0 : 1;
      for (var s = startStep; s <= stepsPerLeg; s++) {
        final t = s / stepsPerLeg;
        final inv = 1.0 - t;
        final lat =
            inv * inv * a.lat + 2 * inv * t * ctrlLat + t * t * b.lat;
        final lng =
            inv * inv * a.lng + 2 * inv * t * ctrlLng + t * t * b.lng;
        result.add(LatLng(lat.clamp(-85.0, 85.0), lng.clamp(-180.0, 180.0)));
      }
    }
    return result;
  }

  Marker _buildMemoryMarker({
    required BentoNode node,
    required int index,
    required bool isSelected,
    required RochyThemeData theme,
  }) {
    final coords = node.mapCoordinates!;
    final color = isSelected
        ? theme.brandAccent
        : (index.isEven ? theme.sage : theme.terracotta);
    final cover = node.mapCoverImage;

    if (_photoPinsMode && cover.isNotEmpty) {
      final size = isSelected ? 54.0 : 44.0;
      return Marker(
        point: LatLng(coords.lat, coords.lng),
        width: size + 16,
        height: size + 16,
        alignment: Alignment.center,
        child: GestureDetector(
          onTap: () => _focusGeoNode(node, index),
          child: Center(
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  width: size,
                  height: size,
                  padding: const EdgeInsets.all(2.6),
                  decoration: BoxDecoration(
                    color: isSelected ? theme.terracotta : Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: Colors.black
                            .withValues(alpha: isSelected ? 0.34 : 0.22),
                        blurRadius: isSelected ? 14 : 9,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: EditorialImage(
                      imageUrl: cover,
                      fit: BoxFit.cover,
                      fallbackScene: EditorialFallbackScene.handsSunday,
                    ),
                  ),
                ),
                if (_showTravelRoute)
                  Positioned(
                    top: -3,
                    right: -3,
                    child: Container(
                      width: 20,
                      height: 20,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: theme.terracotta,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1.8),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.24),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Text(
                        '${index + 1}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          height: 1.0,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Marker(
      point: LatLng(coords.lat, coords.lng),
      width: 168,
      height: 62,
      alignment: Alignment.topCenter,
      child: GestureDetector(
        onTap: () => _focusGeoNode(node, index),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              padding: const EdgeInsets.fromLTRB(5, 4, 10, 4),
              decoration: BoxDecoration(
                color: isSelected ? color : theme.ivorySurface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: isSelected ? Colors.white : color,
                  width: isSelected ? 2.0 : 1.5,
                ),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: Colors.black
                        .withValues(alpha: isSelected ? 0.28 : 0.16),
                    blurRadius: isSelected ? 14 : 8,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (_showTravelRoute)
                    Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? Colors.white
                            : theme.terracotta,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${index + 1}',
                        style: TextStyle(
                          color: isSelected ? color : Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          height: 1.0,
                        ),
                      ),
                    )
                  else if (cover.isNotEmpty)
                    ClipOval(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: EditorialImage(
                          imageUrl: cover,
                          fallbackScene: EditorialFallbackScene.handsSunday,
                        ),
                      ),
                    )
                  else
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? Colors.white.withValues(alpha: 0.22)
                            : color.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.location_on_rounded,
                        size: 14,
                        color: isSelected ? Colors.white : color,
                      ),
                    ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      node.mapPlaceTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: RochyTypography.sansTitle(
                        isSelected ? Colors.white : theme.inkPrimary,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              width: 3,
              height: 8,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapModePill extends StatelessWidget {
  const _MapModePill({
    required this.icon,
    required this.label,
    required this.selected,
    required this.theme,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final RochyThemeData theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? theme.terracotta
              : theme.ivorySurface.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? Colors.white.withValues(alpha: 0.7) : theme.borderTint,
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              icon,
              size: 14,
              color: selected ? const Color(0xFFFAF7F2) : theme.brandAccent,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: RochyTypography.metadata(
                selected ? const Color(0xFFFAF7F2) : theme.inkPrimary,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapRoundAction extends StatelessWidget {
  const _MapRoundAction({
    required this.icon,
    required this.tooltip,
    required this.theme,
    required this.onTap,
    this.isLoading = false,
    this.accentColor,
  });

  final IconData icon;
  final String tooltip;
  final RochyThemeData theme;
  final VoidCallback onTap;
  final bool isLoading;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: theme.ivorySurface.withValues(alpha: 0.96),
        shape: const CircleBorder(),
        elevation: 6,
        shadowColor: Colors.black.withValues(alpha: 0.2),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: theme.borderTint),
            ),
            alignment: Alignment.center,
            child: isLoading
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: accentColor ?? theme.brandAccent,
                    ),
                  )
                : Icon(
                    icon,
                    size: 21,
                    color: accentColor ?? theme.inkPrimary,
                  ),
          ),
        ),
      ),
    );
  }
}

class _MiniMapAction extends StatelessWidget {
  const _MiniMapAction({
    required this.label,
    required this.icon,
    required this.theme,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final RochyThemeData theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: theme.brandAccent.withValues(alpha: 0.11),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 12, color: theme.brandAccent),
            const SizedBox(width: 4),
            Text(
              label,
              style: RochyTypography.metadata(
                theme.brandAccent,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
