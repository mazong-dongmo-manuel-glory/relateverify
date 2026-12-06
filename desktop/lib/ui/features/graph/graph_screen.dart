import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../data/models/graphrag.dart';
import '../../../data/services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../presentation/app_language.dart';
import '../../presentation/public_labels.dart';

class GraphScreen extends StatefulWidget {
  final String? initialSearch;

  const GraphScreen({super.key, this.initialSearch});

  @override
  State<GraphScreen> createState() => _GraphScreenState();
}

class _GraphScreenState extends State<GraphScreen> {
  final ApiService _api = ApiService();
  final TextEditingController _searchController = TextEditingController();
  final TransformationController _transformController =
      TransformationController();
  final GlobalKey _graphViewportKey = GlobalKey();

  List<GraphNode> _nodes = [];
  List<GraphEdge> _edges = [];
  final Map<String, Offset> _positions = {};

  bool _isLoading = true;
  String? _graphNotice;
  GraphNode? _selectedNode;

  /// Node the radial layout is centred on; drawn as the hub by the painter.
  String? _rootId;

  /// Identifies the latest request so that a slower, older one cannot
  /// overwrite the graph when its answer arrives late.
  int _requestSeq = 0;

  static const Size _canvasSize = Size(900, 760);

  final List<String> _quickQueries = [
    'Aurore',
    'Cicerón',
    'Guadalquivir',
    'Whydah',
    'Equiano',
  ];

  @override
  void initState() {
    super.initState();
    final initialSearch = widget.initialSearch?.trim() ?? '';
    if (initialSearch.isNotEmpty) {
      _searchController.text = initialSearch;
      _searchEntity(initialSearch);
    } else {
      _loadInitialGraph();
    }
  }

  @override
  void didUpdateWidget(covariant GraphScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialSearch != oldWidget.initialSearch &&
        (widget.initialSearch?.trim().isNotEmpty ?? false)) {
      _searchController.text = widget.initialSearch!.trim();
      _searchEntity(widget.initialSearch!);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _transformController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialGraph() => _loadGraph(
    () => _api.searchGraph('Aurore', limit: 18),
    reset: true,
    emptyNotice: tr(
      'No result found. Try a specific name, vessel or port.',
      'Aucun résultat trouvé. Essayez un nom, un navire ou un port précis.',
    ),
    errorNotice: tr(
      'The links are not available at the moment.',
      'Les liens ne sont pas disponibles pour le moment.',
    ),
  );

  Future<void> _searchEntity(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;
    await _loadGraph(
      () => _api.searchGraph(q, limit: 20),
      reset: true,
      emptyNotice: tr(
        'No result for “$q”. Try another name, vessel or place.',
        'Aucun résultat pour « $q ». Essayez un autre nom, navire ou lieu.',
      ),
      errorNotice: tr(
        'Search is temporarily unavailable.',
        'La recherche est momentanément indisponible.',
      ),
    );
  }

  Future<void> _expandSelectedNode() async {
    final target = _selectedNode;
    if (target == null) return;
    await _loadGraph(
      () => _api.expandGraph(target.id),
      reset: false,
      emptyNotice: tr(
        'No other documented link for “${target.name}”.',
        'Aucun autre lien documenté pour « ${target.name} ».',
      ),
      errorNotice: tr(
        'The links are temporarily unavailable.',
        'Les liens sont momentanément indisponibles.',
      ),
    );
  }

  /// Runs [fetch] and shows its result, unless the screen was closed or a newer
  /// request was started in the meantime.
  Future<void> _loadGraph(
    Future<GraphNeighborhood> Function() fetch, {
    required bool reset,
    required String emptyNotice,
    required String errorNotice,
  }) async {
    final request = ++_requestSeq;
    setState(() => _isLoading = true);

    GraphNeighborhood? res;
    try {
      res = await fetch();
    } catch (_) {
      res = null;
    }
    if (!mounted || request != _requestSeq) return;

    if (res != null && (res.nodes.isNotEmpty || res.edges.isNotEmpty)) {
      _graphNotice = null;
      _applyGraphData(res.nodes, res.edges, reset: reset);
      return;
    }
    setState(() {
      _graphNotice = res == null ? errorNotice : emptyNotice;
      _isLoading = false;
    });
  }

  void _applyGraphData(
    List<GraphNode> incomingNodes,
    List<GraphEdge> incomingEdges, {
    required bool reset,
  }) {
    if (reset) {
      _nodes = List<GraphNode>.from(incomingNodes);
      _edges = List<GraphEdge>.from(incomingEdges);
      _selectedNode = _nodes.isNotEmpty ? _nodes.first : null;
      _resetCamera();
    } else {
      final existingNodeIds = _nodes.map((n) => n.id).toSet();
      for (final n in incomingNodes) {
        if (!existingNodeIds.contains(n.id)) {
          _nodes.add(n);
          existingNodeIds.add(n.id);
        }
      }
      final existingEdgeKeys = _edges
          .map((e) => '${e.source}|${e.label}|${e.target}')
          .toSet();
      for (final e in incomingEdges) {
        final key = '${e.source}|${e.label}|${e.target}';
        if (!existingEdgeKeys.contains(key)) {
          _edges.add(e);
          existingEdgeKeys.add(key);
        }
      }
    }

    _computeRadialLayout();
    setState(() => _isLoading = false);
  }

  void _computeRadialLayout() {
    _positions.clear();
    _rootId = null;
    if (_nodes.isEmpty) return;

    final center = Offset(_canvasSize.width / 2, _canvasSize.height / 2);
    final rootId = _selectedNode?.id ?? _nodes.first.id;
    _rootId = rootId;
    final nodeIds = _nodes.map((node) => node.id).toSet();
    final neighbors = <String, Set<String>>{};
    for (final edge in _edges) {
      if (!nodeIds.contains(edge.source) || !nodeIds.contains(edge.target)) {
        continue;
      }
      (neighbors[edge.source] ??= <String>{}).add(edge.target);
      (neighbors[edge.target] ??= <String>{}).add(edge.source);
    }
    final depths = <String, int>{rootId: 0};
    final queue = <String>[rootId];
    for (var cursor = 0; cursor < queue.length; cursor++) {
      final id = queue[cursor];
      for (final next in neighbors[id] ?? const <String>{}) {
        if (depths.containsKey(next)) continue;
        depths[next] = depths[id]! + 1;
        queue.add(next);
      }
    }
    // Isolated results stay visible in an outer ring instead of disappearing off-canvas.
    var isolatedDepth =
        (depths.values.isEmpty
            ? 0
            : depths.values.reduce((a, b) => a > b ? a : b)) +
        1;
    for (final node in _nodes) {
      depths.putIfAbsent(node.id, () => isolatedDepth);
    }
    final layers = <int, List<GraphNode>>{};
    for (final node in _nodes) {
      if (node.id == rootId) continue;
      (layers[depths[node.id]!] ??= <GraphNode>[]).add(node);
    }
    _positions[rootId] = center;
    for (final entry in layers.entries) {
      final layer = entry.value;
      final radius = 135.0 + (entry.key - 1) * 125.0;
      for (var i = 0; i < layer.length; i++) {
        final angle = -math.pi / 2 + (2 * math.pi * i / layer.length);
        _positions[layer[i].id] = Offset(
          center.dx + radius * math.cos(angle),
          center.dy + radius * math.sin(angle),
        );
      }
    }
  }

  void _resetCamera() {
    final renderObject = _graphViewportKey.currentContext?.findRenderObject();
    final size = renderObject is RenderBox
        ? renderObject.size
        : const Size(360, 340);
    _transformController.value = Matrix4.identity()
      ..translateByDouble(
        (size.width - _canvasSize.width) / 2,
        (size.height - _canvasSize.height) / 2,
        0,
        1,
      );
  }

  void _zoomBy(double factor) {
    final old = _transformController.value;
    final nextScale = (old.getMaxScaleOnAxis() * factor)
        .clamp(0.45, 2.5)
        .toDouble();
    final appliedFactor = nextScale / old.getMaxScaleOnAxis();
    final center = Offset(_canvasSize.width / 2, _canvasSize.height / 2);
    final current = Matrix4.identity()
      ..translateByDouble(center.dx, center.dy, 0, 1)
      ..scaleByDouble(appliedFactor, appliedFactor, 1, 1)
      ..translateByDouble(-center.dx, -center.dy, 0, 1)
      ..multiply(old);
    setState(() => _transformController.value = current);
  }

  String _displayType(String label) => PublicLabels.entityType(label);

  List<MapEntry<String, Object?>> _selectedDetails(GraphNode node) {
    final entries = node.details.entries
        .where(
          (entry) =>
              entry.value != null &&
              entry.value.toString().isNotEmpty &&
              !RegExp(
                r'(id|uuid|element)',
                caseSensitive: false,
              ).hasMatch(entry.key) &&
              entry.key != 'imputed_variable_labels',
        )
        .toList();
    const priorities = [
      'Year arrived with captives',
      'Year of arrival with captives',
      'Name of vessel',
      'shipname',
      'Flag',
      'Imputed principal place of captive purchase',
      'Imputed principal port of captive disembarkation',
      'Total embarked (IMP)',
      'Total disembarked (IMP)',
      'datearr',
      'source_file',
    ];
    entries.sort((a, b) {
      final aPriority = priorities.indexOf(a.key);
      final bPriority = priorities.indexOf(b.key);
      final ap = aPriority < 0 ? priorities.length : aPriority;
      final bp = bPriority < 0 ? priorities.length : bPriority;
      if (ap != bp) return ap.compareTo(bp);
      return a.key.toLowerCase().compareTo(b.key.toLowerCase());
    });
    return entries.take(8).toList();
  }

  String _displayDetailLabel(String key) {
    switch (key.toLowerCase()) {
      case 'flag':
        return tr('Flag', 'Pavillon');
      case 'name':
        return tr('Name', 'Nom');
      case 'rig':
        return tr('Rig', 'Type de navire');
      case 'tonnage':
      case 'tonmod':
        return 'Tonnage';
      case 'shipname':
        return tr('Vessel', 'Navire');
      case 'year':
      case 'yearam':
      case 'yeardep':
        return tr('Year', 'Année');
      case 'role':
        return tr('Role', 'Rôle');
      case 'ethnonym':
        return tr('Documented origin', 'Origine documentée');
      default:
        return key
            .replaceAllMapped(
              RegExp(r'([a-z])([A-Z])'),
              (m) => '${m[1]} ${m[2]}',
            )
            .replaceAll('_', ' ')
            .toLowerCase();
    }
  }

  String _displayDetailValue(String key, Object? value) {
    if (value == null) return '';
    final normalized = key.toLowerCase();
    if (normalized.contains('flag')) return PublicLabels.flag(value.toString());
    if (normalized.contains('port') || normalized.contains('place')) {
      return PublicLabels.place(value.toString());
    }
    if (normalized.contains('vessel') || normalized.contains('ship')) {
      return PublicLabels.vessel(value.toString());
    }
    return value.toString();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.whiteBg,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Editorial Header
            Text(
              tr(
                'Explore the historical links',
                'Explorer les liens historiques',
              ),
              style: const TextStyle(
                fontFamily: 'serif',
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: AppTheme.inkPrimary,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              tr(
                'Follow the documented links between people, vessels, voyages and places.',
                'Suivez les liens documentés entre personnes, navires, voyages et lieux.',
              ),
              style: const TextStyle(
                fontSize: 11,
                color: AppTheme.inkSecondary,
              ),
            ),
            const SizedBox(height: 10),

            if (_graphNotice != null) ...[
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF7ED),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFED7AA)),
                ),
                child: Text(
                  _graphNotice!,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF9A3412),
                  ),
                ),
              ),
            ],

            // 2. Search bar + quick entity chips
            Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: AppTheme.surfaceBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.borderCol),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.search,
                    size: 16,
                    color: AppTheme.inkSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      onSubmitted: _searchEntity,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.inkPrimary,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        fillColor: Colors.transparent,
                        hintText: tr(
                          'Search for a person, a vessel or a place…',
                          'Rechercher une personne, un navire ou un lieu…',
                        ),
                        hintStyle: const TextStyle(
                          color: AppTheme.inkSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => _searchEntity(_searchController.text),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4),
                      child: Icon(
                        Icons.arrow_forward,
                        size: 16,
                        color: AppTheme.crimsonAccent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),

            // Quick entity chips
            SizedBox(
              height: 26,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _quickQueries.length,
                separatorBuilder: (context, index) => const SizedBox(width: 6),
                itemBuilder: (ctx, idx) {
                  final term = _quickQueries[idx];
                  return InkWell(
                    onTap: () {
                      _searchController.text = term;
                      _searchEntity(term);
                    },
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      height: 26,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: AppTheme.whiteBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppTheme.borderCol),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        term,
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.inkSecondary,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),

            // 3. Category Legend
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _buildLegendChip(
                  tr('Person', 'Personne'),
                  const Color(0xFFF59E0B),
                ),
                _buildLegendChip(
                  tr('Vessel', 'Navire'),
                  const Color(0xFF2563EB),
                ),
                _buildLegendChip('Voyage', AppTheme.crimsonAccent),
                _buildLegendChip(
                  tr('Port and place', 'Port et lieu'),
                  const Color(0xFF64748B),
                ),
                _buildLegendChip(
                  tr('Historical source', 'Source historique'),
                  const Color(0xFF16A34A),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // 4. Dynamic Interactive Star/Radial Graph Canvas
            Container(
              key: _graphViewportKey,
              height: 340,
              decoration: BoxDecoration(
                color: AppTheme.surfaceBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderCol, width: 1.0),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  InteractiveViewer(
                    transformationController: _transformController,
                    constrained: false,
                    boundaryMargin: const EdgeInsets.all(240),
                    minScale: 0.45,
                    maxScale: 2.5,
                    child: GestureDetector(
                      onTapUp: (details) {
                        final tapPos = details.localPosition;
                        for (final n in _nodes) {
                          final pos = _positions[n.id];
                          if (pos != null && (pos - tapPos).distance < 32) {
                            setState(() => _selectedNode = n);
                            return;
                          }
                        }
                      },
                      child: CustomPaint(
                        size: _canvasSize,
                        painter: DynamicKnowledgeGraphPainter(
                          nodes: _nodes,
                          edges: _edges,
                          positions: _positions,
                          selectedNodeId: _selectedNode?.id,
                          centerNodeId: _rootId,
                        ),
                      ),
                    ),
                  ),

                  // Node & edge live count badge
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.whiteBg.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: AppTheme.borderCol),
                      ),
                      child: Text(
                        tr(
                          '${_nodes.length} items • ${_edges.length} documented links',
                          '${_nodes.length} éléments • ${_edges.length} liens documentés',
                        ),
                        style: const TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.inkSecondary,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  ),

                  // Zoom & Reset Controls
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      height: 28,
                      decoration: BoxDecoration(
                        color: AppTheme.whiteBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppTheme.borderCol),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          InkWell(
                            onTap: () => _zoomBy(0.85),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 9),
                              child: Text(
                                '−',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.inkPrimary,
                                ),
                              ),
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 14,
                            color: AppTheme.borderCol,
                          ),
                          InkWell(
                            onTap: _resetCamera,
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 7),
                              child: Icon(
                                Icons.center_focus_strong,
                                size: 13,
                                color: AppTheme.inkSecondary,
                              ),
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 14,
                            color: AppTheme.borderCol,
                          ),
                          InkWell(
                            onTap: () => _zoomBy(1.18),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 9),
                              child: Text(
                                '+',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.inkPrimary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  if (_isLoading)
                    Container(
                      color: AppTheme.surfaceBg.withValues(alpha: 0.6),
                      alignment: Alignment.center,
                      child: const CircularProgressIndicator(
                        color: AppTheme.crimsonAccent,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // 5. Dynamic Selected Node Inspector
            if (_selectedNode != null)
              Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                decoration: BoxDecoration(
                  color: AppTheme.whiteBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.borderCol, width: 1.0),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppTheme.borderCol,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _displayType(_selectedNode!.label),
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.crimsonAccent,
                            letterSpacing: 0.5,
                          ),
                        ),
                        Text(
                          tr('SELECTED ITEM', 'ÉLÉMENT SÉLECTIONNÉ'),
                          style: const TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.inkMuted,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _selectedNode!.name,
                      style: const TextStyle(
                        fontFamily: 'serif',
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if ((_selectedNode!.details['imputed_variable_labels']
                            is List) &&
                        (_selectedNode!.details['imputed_variable_labels']
                                as List)
                            .isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: Text(
                          tr(
                            'Some values in this record are estimates flagged by the source.',
                            'Certaines valeurs de ce registre sont des estimations signalées par la source.',
                          ),
                          style: TextStyle(
                            fontSize: 10,
                            color: AppTheme.inkSecondary,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    ..._selectedDetails(_selectedNode!).map(
                      (e) => Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _displayDetailLabel(e.key),
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppTheme.inkSecondary,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Flexible(
                              child: Text(
                                _displayDetailValue(e.key, e.value),
                                textAlign: TextAlign.right,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.inkPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 36,
                      child: OutlinedButton(
                        onPressed: _isLoading ? null : _expandSelectedNode,
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(
                            color: AppTheme.crimsonAccent,
                            width: 1.0,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                        child: Text(
                          _isLoading
                              ? tr('Loading links…', 'Chargement des liens…')
                              : tr(
                                  'Show the links around this item',
                                  'Voir les liens autour de cet élément',
                                ),
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.crimsonAccent,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegendChip(String label, Color dotColor) {
    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: AppTheme.whiteBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.borderCol, width: 1.0),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              color: AppTheme.inkSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

enum _NodeCategory { person, vessel, voyage, source, resistance, place }

/// Peintre dynamique multi-nœuds / multi-relations (rendu réel des données RelateDB & Cypher 25)
class DynamicKnowledgeGraphPainter extends CustomPainter {
  final List<GraphNode> nodes;
  final List<GraphEdge> edges;
  final Map<String, Offset> positions;
  final String? selectedNodeId;

  /// Node at the centre of the radial layout.
  final String? centerNodeId;

  DynamicKnowledgeGraphPainter({
    required this.nodes,
    required this.edges,
    required this.positions,
    required this.selectedNodeId,
    required this.centerNodeId,
  });

  /// Legend category of a node, from the engine's labels: graph labels
  /// (Person, Captain, Owner, Vessel, Voyage, Place, ArchiveSource…) and
  /// archive record kinds (documented_person, vessel_name, source_citation…).
  static _NodeCategory _categoryOf(GraphNode n) {
    final lbl = n.label.toLowerCase();
    if (lbl.contains('person') ||
        lbl == 'captain' ||
        lbl == 'owner' ||
        lbl == 'enslaver_attribution') {
      return _NodeCategory.person;
    }
    if (lbl.contains('vessel')) return _NodeCategory.vessel;
    if (lbl.contains('voyage')) return _NodeCategory.voyage;
    if (lbl.contains('archive') || lbl.contains('source')) {
      return _NodeCategory.source;
    }
    if (lbl.contains('resistance')) return _NodeCategory.resistance;
    return _NodeCategory.place;
  }

  Color _colorForNode(GraphNode n) {
    switch (_categoryOf(n)) {
      case _NodeCategory.person:
        return const Color(0xFFF59E0B);
      case _NodeCategory.vessel:
        return const Color(0xFF2563EB);
      case _NodeCategory.voyage:
        return AppTheme.crimsonAccent;
      case _NodeCategory.source:
        return const Color(0xFF16A34A);
      case _NodeCategory.resistance:
        return const Color(0xFFDC2626);
      case _NodeCategory.place:
        return const Color(0xFF64748B);
    }
  }

  IconData _iconForNode(GraphNode n) {
    switch (_categoryOf(n)) {
      case _NodeCategory.person:
        return Icons.person_outline;
      case _NodeCategory.vessel:
        return Icons.directions_boat_outlined;
      case _NodeCategory.voyage:
        return Icons.route;
      case _NodeCategory.source:
        return Icons.archive_outlined;
      case _NodeCategory.resistance:
        return Icons.warning_amber_rounded;
      case _NodeCategory.place:
        return Icons.place_outlined;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Grille de micro-points muséale
    final dotPaint = Paint()
      ..color = const Color(0xFFCBD5E1)
      ..style = PaintingStyle.fill;
    for (double x = 16; x < size.width; x += 28) {
      for (double y = 16; y < size.height; y += 28) {
        canvas.drawCircle(Offset(x, y), 0.8, dotPaint);
      }
    }

    // 2. Arêtes et badges de relations
    final edgePaint = Paint()
      ..color = const Color(0xFFCBD5E1)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    for (final e in edges) {
      final p1 = positions[e.source];
      final p2 = positions[e.target];
      if (p1 == null || p2 == null) continue;
      canvas.drawLine(p1, p2, edgePaint);

      if (edges.length <= 28) {
        final mid = Offset((p1.dx + p2.dx) / 2, (p1.dy + p2.dy) / 2);
        _drawRelationBadge(canvas, mid, PublicLabels.relation(e.label));
      }
    }

    // 3. Nœuds dynamiques
    for (int i = 0; i < nodes.length; i++) {
      final n = nodes[i];
      final pos = positions[n.id];
      if (pos == null) continue;

      final isCenter = (n.id == centerNodeId);
      final isSelected = (n.id == selectedNodeId);
      final color = _colorForNode(n);
      final radius = isCenter ? 26.0 : 18.0;

      if (isSelected || isCenter) {
        final haloPaint = Paint()
          ..color = color.withValues(alpha: isSelected ? 0.18 : 0.09)
          ..style = PaintingStyle.fill;
        canvas.drawCircle(pos, radius + 8, haloPaint);
      }

      canvas.drawCircle(pos, radius, Paint()..color = AppTheme.whiteBg);
      canvas.drawCircle(
        pos,
        radius,
        Paint()
          ..color = color
          ..strokeWidth = isSelected ? 2.4 : 1.5
          ..style = PaintingStyle.stroke,
      );

      final icon = _iconForNode(n);
      final iconPainter = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(
            fontSize: radius * 0.9,
            fontFamily: icon.fontFamily,
            package: icon.fontPackage,
            color: color,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      iconPainter.paint(
        canvas,
        Offset(pos.dx - iconPainter.width / 2, pos.dy - iconPainter.height / 2),
      );

      final shortName = n.name.length > 22
          ? '${n.name.substring(0, 21)}…'
          : n.name;
      final labelPainter = TextPainter(
        text: TextSpan(
          text: shortName,
          style: TextStyle(
            fontFamily: isCenter ? 'serif' : null,
            fontSize: isCenter ? 11 : 9,
            fontWeight: isCenter || isSelected
                ? FontWeight.bold
                : FontWeight.w600,
            color: AppTheme.inkPrimary,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      labelPainter.paint(
        canvas,
        Offset(pos.dx - labelPainter.width / 2, pos.dy + radius + 4),
      );
    }
  }

  void _drawRelationBadge(Canvas canvas, Offset pos, String text) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          fontSize: 6.5,
          fontWeight: FontWeight.bold,
          color: AppTheme.inkSecondary,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final rect = Rect.fromCenter(center: pos, width: tp.width + 8, height: 12);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(3)),
      Paint()..color = AppTheme.whiteBg,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(3)),
      Paint()
        ..color = AppTheme.borderCol
        ..strokeWidth = 0.7
        ..style = PaintingStyle.stroke,
    );
    tp.paint(canvas, Offset(pos.dx - tp.width / 2, pos.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
