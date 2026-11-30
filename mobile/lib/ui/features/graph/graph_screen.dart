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
  bool _isLoading = false;

  late GraphNode _selectedNode;
  double _zoomScale = 1.0;

  @override
  void initState() {
    super.initState();
    _buildFigmaStarGraph();
  }

  void _buildFigmaStarGraph() {
    final aurore = GraphNode(
      id: 'v_aurore',
      label: 'Navire',
      name: 'L’Aurore',
      color: '#9E2A2B',
      details: const {
        'Pavillon': 'France',
        'Tonnage': '280 tx',
        'Capitaine': 'De La Vergnier',
      },
    );

    setState(() {
      _nodes = [
        aurore,
        GraphNode(
          id: 'arc_30001',
          label: 'Archive',
          name: 'Archive 30001',
          color: '#16A34A',
          details: const {'Source': 'SlaveVoyages Documented'},
        ),
        GraphNode(
          id: 'vy_aurore_1784',
          label: 'Voyage',
          name: 'vy_aurore_1784',
          color: '#9E2A2B',
          details: const {'Année': '1784', 'Statut': 'Complété'},
        ),
        GraphNode(
          id: 'cap_francais',
          label: 'Lieu',
          name: 'Cap-Français',
          color: '#64748B',
          details: const {'Pays': 'Saint-Domingue', 'Rôle': 'Débarquement'},
        ),
        GraphNode(
          id: 'ouidah',
          label: 'Lieu',
          name: 'Ouidah',
          color: '#64748B',
          details: const {'Pays': 'Bénin', 'Rôle': 'Embarquement'},
        ),
      ];

      _edges = [
        GraphEdge(id: 'e1', source: 'v_aurore', target: 'arc_30001', label: 'DOCUMENTED_BY'),
        GraphEdge(id: 'e2', source: 'v_aurore', target: 'vy_aurore_1784', label: 'OPERATED_VOYAGE'),
        GraphEdge(id: 'e3', source: 'vy_aurore_1784', target: 'cap_francais', label: 'DISEMBARKED_AT'),
        GraphEdge(id: 'e4', source: 'vy_aurore_1784', target: 'ouidah', label: 'EMBARKED_AT'),
      ];

      _selectedNode = aurore;
    });
  }

  Future<void> _expandNeighborhood() async {
    setState(() => _isLoading = true);
    try {
      final res = await _api.expandGraph(_selectedNode.id);
      if (res.nodes.isNotEmpty) {
        final existingIds = _nodes.map((n) => n.id).toSet();
        final newNodes = res.nodes.where((n) => !existingIds.contains(n.id)).toList();
        setState(() {
          _nodes.addAll(newNodes);
          _edges.addAll(res.edges);
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
      }
    } catch (_) {
      setState(() => _isLoading = false);
    }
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
            // 1. Editorial Header (Figma 2:148)
            const Text(
              'Graphe de Connaissances',
              style: TextStyle(
                fontFamily: 'serif',
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: AppTheme.inkPrimary,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 3),
            const Text(
              'Cypher 25 · Visualisation en Étoile Déterministe',
              style: TextStyle(
                fontSize: 10,
                color: AppTheme.inkSecondary,
                letterSpacing: -0.1,
              ),
            ),
            const SizedBox(height: 12),

            // 2. Category Legend (Figma 2:466)
            Column(
              children: [
                Row(
                  children: [
                    _buildLegendChip('Personne', const Color(0xFFF59E0B)),
                    const SizedBox(width: 6),
                    _buildLegendChip('Navire', const Color(0xFF2563EB)),
                    const SizedBox(width: 6),
                    _buildLegendChip('Voyage', AppTheme.crimsonAccent),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _buildLegendChip('Lieu', const Color(0xFF64748B)),
                    const SizedBox(width: 6),
                    _buildLegendChip('Archive', const Color(0xFF16A34A)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),

            // 3. Deterministic Star Graph Canvas (Figma 2:484)
            Container(
              height: 354,
              decoration: BoxDecoration(
                color: AppTheme.surfaceBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderCol, width: 1.0),
              ),
              child: LayoutBuilder(
                builder: (ctx, constraints) {
                  final canvasW = constraints.maxWidth;
                  final canvasH = constraints.maxHeight;

                  return Stack(
                    children: [
                      // Graph Interactive Canvas
                      GestureDetector(
                        onTapUp: (details) {
                          final tapPos = details.localPosition;
                          final center = Offset(canvasW * 0.50, canvasH * 0.35);

                          // Test de clic sur L'Aurore
                          if ((center - tapPos).distance < 35) {
                            setState(() => _selectedNode = _nodes[0]);
                            return;
                          }

                          // Test de clic sur les 4 nœuds satellites
                          final nodeCoords = {
                            'arc_30001': Offset(canvasW * 0.20, canvasH * 0.16),
                            'vy_aurore_1784': Offset(canvasW * 0.50, canvasH * 0.65),
                            'cap_francais': Offset(canvasW * 0.20, canvasH * 0.85),
                            'ouidah': Offset(canvasW * 0.80, canvasH * 0.85),
                          };

                          for (final entry in nodeCoords.entries) {
                            if ((entry.value - tapPos).distance < 25) {
                              final match = _nodes.firstWhere((n) => n.id == entry.key, orElse: () => _nodes[0]);
                              setState(() => _selectedNode = match);
                              return;
                            }
                          }
                        },
                        child: CustomPaint(
                          size: Size(canvasW, canvasH),
                          painter: DeterministicStarGraphPainter(
                            nodes: _nodes,
                            edges: _edges,
                            selectedNodeId: _selectedNode.id,
                            scale: _zoomScale,
                          ),
                        ),
                      ),

                      // Top indicator: 5 NŒUDS / 4 RELATIONS
                      Positioned(
                        top: 12,
                        left: 12,
                        child: Text(
                          '${_nodes.length} NŒUDS  /  ${_edges.length} RELATIONS',
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.inkSecondary,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),

                      // Zoom Controls (+ / -) (Figma 2:732)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          height: 28,
                          decoration: BoxDecoration(
                            color: AppTheme.whiteBg,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AppTheme.borderCol, width: 1.0),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              InkWell(
                                onTap: () => setState(() => _zoomScale = (_zoomScale - 0.15).clamp(0.6, 2.0)),
                                borderRadius: const BorderRadius.horizontal(left: Radius.circular(20)),
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 10),
                                  child: Text('−', style: TextStyle(fontSize: 16, color: AppTheme.inkPrimary, fontWeight: FontWeight.bold)),
                                ),
                              ),
                              Container(width: 1, height: 16, color: AppTheme.borderCol),
                              InkWell(
                                onTap: () => setState(() => _zoomScale = (_zoomScale + 0.15).clamp(0.6, 2.0)),
                                borderRadius: const BorderRadius.horizontal(right: Radius.circular(20)),
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 10),
                                  child: Text('+', style: TextStyle(fontSize: 15, color: AppTheme.inkPrimary, fontWeight: FontWeight.bold)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 10),

            // 4. Selected Node Inspector · L'Aurore (Figma 2:735)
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
                  // Drag handle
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

                  // Category subtitle
                  Text(
                    '${_selectedNode.label.toUpperCase()} (${_selectedNode.label == "Navire" ? "VESSEL" : _selectedNode.label.toUpperCase()})',
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.inkSecondary,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 6),

                  // Node title and status
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _selectedNode.name,
                        style: const TextStyle(
                          fontFamily: 'serif',
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.inkPrimary,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const Text(
                        'NŒUD SÉLECTIONNÉ',
                        style: TextStyle(
                          fontSize: 8,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.inkMuted,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Properties metadata
                  ..._selectedNode.details.entries.map((e) => Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              e.key,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppTheme.inkSecondary,
                              ),
                            ),
                            Text(
                              '${e.value}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.inkPrimary,
                              ),
                            ),
                          ],
                        ),
                      )),
                  const SizedBox(height: 12),

                  // Expand neighborhood button
                  SizedBox(
                    width: double.infinity,
                    height: 36,
                    child: OutlinedButton(
                      onPressed: _isLoading ? null : _expandNeighborhood,
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppTheme.crimsonAccent, width: 1.0),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      child: Text(
                        _isLoading
                            ? 'Déploiement en cours…'
                            : '+ Déployer le Voisinage (25 NŒUDS CYPHER 25)',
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
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: AppTheme.inkSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Peintre du graphe en étoile déterministe (Figma 2:484)
class DeterministicStarGraphPainter extends CustomPainter {
  final List<GraphNode> nodes;
  final List<GraphEdge> edges;
  final String selectedNodeId;
  final double scale;

  DeterministicStarGraphPainter({
    required this.nodes,
    required this.edges,
    required this.selectedNodeId,
    required this.scale,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Grille de points (Graph grid points - Figma 2:485 à 2:694)
    final dotPaint = Paint()
      ..color = const Color(0xFFCBD5E1)
      ..style = PaintingStyle.fill;

    for (double x = 12; x < size.width; x += 24) {
      for (double y = 14; y < size.height; y += 24) {
        canvas.drawCircle(Offset(x, y), 0.8, dotPaint);
      }
    }

    // Coordonnées déterministes centrées
    final center = Offset(size.width * 0.50, size.height * 0.35);
    final pArchive = Offset(size.width * 0.20, size.height * 0.16);
    final pVoyage = Offset(size.width * 0.50, size.height * 0.65);
    final pCapFrancais = Offset(size.width * 0.20, size.height * 0.85);
    final pOuidah = Offset(size.width * 0.80, size.height * 0.85);

    // 2. Relations typées (Lignes et Badges)
    final edgePaint = Paint()
      ..color = const Color(0xFFCBD5E1)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    // L'Aurore -> Archive
    canvas.drawLine(center, pArchive, edgePaint);
    _drawRelationBadge(canvas, (center + pArchive) / 2, 'DOCUMENTED_BY');

    // L'Aurore -> Voyage
    canvas.drawLine(center, pVoyage, edgePaint);
    _drawRelationBadge(canvas, (center + pVoyage) / 2, 'OPERATED_VOYAGE');

    // Voyage -> Cap-Français
    canvas.drawLine(pVoyage, pCapFrancais, edgePaint);
    _drawRelationBadge(canvas, (pVoyage + pCapFrancais) / 2, 'DISEMBARKED_AT');

    // Voyage -> Ouidah
    canvas.drawLine(pVoyage, pOuidah, edgePaint);
    _drawRelationBadge(canvas, (pVoyage + pOuidah) / 2, 'EMBARKED_AT');

    // 3. Dessiner les nœuds satellites
    _drawNode(canvas, pArchive, 'Archive 30001', const Color(0xFF16A34A), Icons.archive_outlined, 17);
    _drawNode(canvas, pVoyage, 'vy_aurore_1784', AppTheme.crimsonAccent, Icons.route, 22);
    _drawNode(canvas, pCapFrancais, 'Cap-Français', const Color(0xFF64748B), Icons.place_outlined, 17);
    _drawNode(canvas, pOuidah, 'Ouidah', const Color(0xFF64748B), Icons.place_outlined, 17);

    // 4. Dessiner le nœud central L'Aurore avec focus ring
    final isAuroreSelected = (selectedNodeId == 'v_aurore');

    // Halo extérieur (Figma 2:711 : 70px)
    final haloPaint = Paint()
      ..color = AppTheme.crimsonAccent.withValues(alpha: isAuroreSelected ? 0.15 : 0.08)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, 35, haloPaint);

    // Cercle principal (Figma 2:712 : 60px)
    final centerCirclePaint = Paint()
      ..color = AppTheme.whiteBg
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, 30, centerCirclePaint);

    final centerBorderPaint = Paint()
      ..color = AppTheme.crimsonAccent
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(center, 30, centerBorderPaint);

    // Icône navire
    final iconPainter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(Icons.directions_boat_filled.codePoint),
        style: TextStyle(
          fontSize: 22,
          fontFamily: Icons.directions_boat_filled.fontFamily,
          package: Icons.directions_boat_filled.fontPackage,
          color: AppTheme.crimsonAccent,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    iconPainter.paint(canvas, Offset(center.dx - iconPainter.width / 2, center.dy - iconPainter.height / 2));

    // Label L'Aurore
    final namePainter = TextPainter(
      text: const TextSpan(
        text: 'L’Aurore',
        style: TextStyle(
          fontFamily: 'serif',
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: AppTheme.inkPrimary,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    namePainter.paint(canvas, Offset(center.dx - namePainter.width / 2, center.dy + 34));
  }

  void _drawNode(Canvas canvas, Offset pos, String label, Color color, IconData icon, double radius) {
    final bgPaint = Paint()
      ..color = AppTheme.whiteBg
      ..style = PaintingStyle.fill;
    canvas.drawCircle(pos, radius, bgPaint);

    final borderPaint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(pos, radius, borderPaint);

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
    iconPainter.paint(canvas, Offset(pos.dx - iconPainter.width / 2, pos.dy - iconPainter.height / 2));

    final labelPainter = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w600,
          color: AppTheme.inkPrimary,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    labelPainter.paint(canvas, Offset(pos.dx - labelPainter.width / 2, pos.dy + radius + 4));
  }

  void _drawRelationBadge(Canvas canvas, Offset pos, String text) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          fontSize: 7,
          fontWeight: FontWeight.bold,
          color: AppTheme.inkSecondary,
          letterSpacing: 0.2,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final badgeRect = Rect.fromCenter(
      center: pos,
      width: tp.width + 10,
      height: 14,
    );

    final badgeBg = Paint()
      ..color = AppTheme.whiteBg
      ..style = PaintingStyle.fill;
    canvas.drawRRect(RRect.fromRectAndRadius(badgeRect, const Radius.circular(4)), badgeBg);

    final badgeBorder = Paint()
      ..color = AppTheme.borderCol
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;
    canvas.drawRRect(RRect.fromRectAndRadius(badgeRect, const Radius.circular(4)), badgeBorder);

    tp.paint(canvas, Offset(pos.dx - tp.width / 2, pos.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
