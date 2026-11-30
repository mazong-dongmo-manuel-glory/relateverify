import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../data/models/graphrag.dart';
import '../../../data/services/api_service.dart';
import '../../theme/app_theme.dart';

class GraphScreen extends StatefulWidget {
  const GraphScreen({super.key});

  @override
  State<GraphScreen> createState() => _GraphScreenState();
}

class _GraphScreenState extends State<GraphScreen> {
  final ApiService _api = ApiService();

  List<GraphNode> _nodes = [];
  List<GraphEdge> _edges = [];
  bool _isLoading = true;
  GraphNode? _selectedNode;

  // Positions calculées pour le rendu CustomPainter
  final Map<String, Offset> _nodePositions = {};

  @override
  void initState() {
    super.initState();
    _loadInitialGraph();
  }

  Future<void> _loadInitialGraph() async {
    setState(() => _isLoading = true);
    try {
      final res = await _api.expandGraph('v_aurore');
      _setGraphData(res);
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  void _setGraphData(GraphNeighborhood neigh) {
    _nodes = neigh.nodes;
    _edges = neigh.edges;

    // Calcul d'un layout circulaire / en étoile centré
    _nodePositions.clear();
    if (_nodes.isNotEmpty) {
      final center = const Offset(180, 200);
      _nodePositions[_nodes[0].id] = center;

      final count = _nodes.length - 1;
      final radius = 120.0;
      for (int i = 1; i < _nodes.length; i++) {
        final angle = (2 * math.pi * (i - 1)) / (count > 0 ? count : 1);
        final x = center.dx + radius * math.cos(angle);
        final y = center.dy + radius * math.sin(angle);
        _nodePositions[_nodes[i].id] = Offset(x, y);
      }
    }

    setState(() => _isLoading = false);
  }

  Future<void> _expandNode(String nodeId) async {
    setState(() => _isLoading = true);
    try {
      final res = await _api.expandGraph(nodeId);
      final existingIds = _nodes.map((n) => n.id).toSet();
      final newNodes = res.nodes.where((n) => !existingIds.contains(n.id)).toList();

      setState(() {
        _nodes.addAll(newNodes);
        _edges.addAll(res.edges);
        _recalculateLayout();
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  void _recalculateLayout() {
    final center = const Offset(180, 200);
    _nodePositions.clear();
    for (int i = 0; i < _nodes.length; i++) {
      final r = 60.0 + (i ~/ 8) * 55.0;
      final angle = (2 * math.pi * (i % 8)) / 8;
      final x = center.dx + r * math.cos(angle);
      final y = center.dy + r * math.sin(angle);
      _nodePositions[_nodes[i].id] = Offset(x, y);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Graphe Cypher 25', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        actions: [
          IconButton(icon: const Icon(Icons.refresh, size: 20), onPressed: _loadInitialGraph),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.amberAccent))
          : Column(
              children: [
                // Légende interactive
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  color: AppTheme.surfaceBg,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildLegendItem('Personne', AppTheme.amberAccent),
                        _buildLegendItem('Navire', AppTheme.cyanAccent),
                        _buildLegendItem('Voyage', const Color(0xFF3B82F6)),
                        _buildLegendItem('Lieu', AppTheme.indigoAccent),
                        _buildLegendItem('Archive', AppTheme.emeraldAccent),
                      ],
                    ),
                  ),
                ),

                // Canvas du graphe interactif avec zoom et sélection
                Expanded(
                  child: InteractiveViewer(
                    boundaryMargin: const EdgeInsets.all(80),
                    minScale: 0.5,
                    maxScale: 2.5,
                    child: GestureDetector(
                      onTapUp: (details) {
                        final tapPos = details.localPosition;
                        for (final n in _nodes) {
                          final pos = _nodePositions[n.id];
                          if (pos != null && (pos - tapPos).distance < 24) {
                            setState(() => _selectedNode = n);
                            return;
                          }
                        }
                        setState(() => _selectedNode = null);
                      },
                      child: CustomPaint(
                        size: const Size(380, 420),
                        painter: KnowledgeGraphPainter(
                          nodes: _nodes,
                          edges: _edges,
                          positions: _nodePositions,
                          selectedNodeId: _selectedNode?.id,
                        ),
                      ),
                    ),
                  ),
                ),

                // Volet rétractable d'inspection du nœud sélectionné
                if (_selectedNode != null)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: const BoxDecoration(
                      color: AppTheme.cardBg,
                      border: Border(top: BorderSide(color: AppTheme.borderCol)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: Color(int.parse(_selectedNode!.color.replaceFirst('#', '0xFF'))).withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                _selectedNode!.label,
                                style: TextStyle(
                                  color: Color(int.parse(_selectedNode!.color.replaceFirst('#', '0xFF'))),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            Text(_selectedNode!.id, style: const TextStyle(fontSize: 10, color: Colors.white38, fontFamily: 'monospace')),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _selectedNode!.name,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: () => _expandNode(_selectedNode!.id),
                            icon: const Icon(Icons.hub, size: 16),
                            label: const Text('+ Déployer le Voisinage (25 nœuds)'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.borderCol,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _buildLegendItem(String label, Color color) {
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Row(
        children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(fontSize: 10, color: Colors.white70)),
        ],
      ),
    );
  }
}

class KnowledgeGraphPainter extends CustomPainter {
  final List<GraphNode> nodes;
  final List<GraphEdge> edges;
  final Map<String, Offset> positions;
  final String? selectedNodeId;

  KnowledgeGraphPainter({
    required this.nodes,
    required this.edges,
    required this.positions,
    this.selectedNodeId,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final edgePaint = Paint()
      ..color = const Color(0xFF334155)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    // 1. Dessiner les arêtes
    for (final e in edges) {
      final p1 = positions[e.source];
      final p2 = positions[e.target];
      if (p1 != null && p2 != null) {
        canvas.drawLine(p1, p2, edgePaint);
      }
    }

    // 2. Dessiner les nœuds
    for (final n in nodes) {
      final p = positions[n.id];
      if (p == null) continue;

      final isSelected = n.id == selectedNodeId;
      final nodeColor = Color(int.parse(n.color.replaceFirst('#', '0xFF')));

      final fillPaint = Paint()
        ..color = nodeColor
        ..style = PaintingStyle.fill;

      final strokePaint = Paint()
        ..color = isSelected ? Colors.white : const Color(0xFF070A11)
        ..strokeWidth = isSelected ? 3 : 2
        ..style = PaintingStyle.stroke;

      canvas.drawCircle(p, isSelected ? 18 : 14, fillPaint);
      canvas.drawCircle(p, isSelected ? 18 : 14, strokePaint);

      // Texte du nom du nœud
      final textSpan = TextSpan(
        text: n.name,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.bold,
          shadows: [Shadow(color: Colors.black, blurRadius: 4)],
        ),
      );
      final textPainter = TextPainter(
        text: textSpan,
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 80);

      textPainter.paint(canvas, Offset(p.dx - textPainter.width / 2, p.dy + 18));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
