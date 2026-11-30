import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

class RoutesScreen extends StatefulWidget {
  final Function(String searchPort)? onNavigateToPortVoyages;

  const RoutesScreen({super.key, this.onNavigateToPortVoyages});

  @override
  State<RoutesScreen> createState() => _RoutesScreenState();
}

/// Modèle représentant un navire en traversée active dans le Timelapse
class TimelapseShip {
  final String id;
  final String vesselName;
  final String flag;
  final Color flagColor;
  final String embarkPort;
  final String disembarkPort;
  final int year;
  final int embarked;
  final int disembarked;
  final double mortality;
  final Offset p0; // Départ (Afrique)
  final Offset p1; // Point de contrôle (Courbure océanique)
  final Offset p2; // Arrivée (Amériques / Caraïbes)
  double progress; // 0.0 -> 1.0
  final double speed;

  TimelapseShip({
    required this.id,
    required this.vesselName,
    required this.flag,
    required this.flagColor,
    required this.embarkPort,
    required this.disembarkPort,
    required this.year,
    required this.embarked,
    required this.disembarked,
    required this.mortality,
    required this.p0,
    required this.p1,
    required this.p2,
    this.progress = 0.0,
    required this.speed,
  });

  Offset get currentPosition {
    final t = progress.clamp(0.0, 1.0);
    final x = (1 - t) * (1 - t) * p0.dx + 2 * (1 - t) * t * p1.dx + t * t * p2.dx;
    final y = (1 - t) * (1 - t) * p0.dy + 2 * (1 - t) * t * p1.dy + t * t * p2.dy;
    return Offset(x, y);
  }
}

class _RoutesScreenState extends State<RoutesScreen> with SingleTickerProviderStateMixin {
  bool _isLoading = true;

  // Animation continue des navires (60 FPS)
  late AnimationController _animController;

  // Contrôles Time-Lapse SlaveVoyages.org (1514 - 1866)
  double _currentYear = 1784;
  bool _isPlaying = true;
  double _playbackSpeed = 1.0; // 1x, 2x, 5x
  final double _minYear = 1514;
  final double _maxYear = 1866;

  // Flotte de navires actifs en mer
  final List<TimelapseShip> _activeShips = [];

  // Filtre par Pavillon (SlaveVoyages Flag Color Scheme)
  String _selectedFlagFilter = 'Tous';
  final List<String> _flags = [
    'Tous',
    'Portugal',
    'Royaume-Uni',
    'France',
    'Espagne',
    'Pays-Bas',
    'États-Unis',
  ];

  // Statistiques cumulées live
  int _cumulatedVoyages = 0;
  int _cumulatedEmbarked = 0;
  int _cumulatedDisembarked = 0;

  // Répartition par pavillon
  final Map<String, int> _flagDistribution = {
    'Portugal': 0,
    'Royaume-Uni': 0,
    'France': 0,
    'Espagne': 0,
    'Pays-Bas': 0,
    'États-Unis': 0,
  };

  // Navire inspecté au tap
  TimelapseShip? _inspectedShip;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..addListener(_updatePhysics);
    _animController.repeat();

    _loadData();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  Color _getFlagColor(String flag) {
    switch (flag.toLowerCase()) {
      case 'portugal':
      case 'brésil':
      case 'bresil':
        return const Color(0xFF16A34A); // Vert (SlaveVoyages Portugal/Brazil)
      case 'royaume-uni':
      case 'great britain':
        return const Color(0xFFDC2626); // Rouge (SlaveVoyages Great Britain)
      case 'france':
        return const Color(0xFF2563EB); // Bleu (SlaveVoyages France)
      case 'espagne':
      case 'spain':
        return const Color(0xFFF59E0B); // Ambre / Or (SlaveVoyages Spain)
      case 'pays-bas':
      case 'netherlands':
        return const Color(0xFFEA580C); // Orange (SlaveVoyages Netherlands)
      case 'états-unis':
      case 'usa':
        return const Color(0xFF7C3AED); // Violet (SlaveVoyages USA)
      default:
        return const Color(0xFF06B6D4);
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      _spawnInitialFleet();
      _recalculateStats();

      setState(() => _isLoading = false);
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  void _spawnInitialFleet() {
    _activeShips.clear();
    final rng = math.Random(42);

    // Ports africains et américains réels
    final africanPorts = [
      {'name': 'Ouidah', 'lon': 2.08, 'lat': 6.36},
      {'name': 'Bonny', 'lon': 7.17, 'lat': 4.45},
      {'name': 'Île de Gorée', 'lon': -17.40, 'lat': 14.67},
      {'name': 'Luanda', 'lon': 13.23, 'lat': -8.84},
      {'name': 'Elmina', 'lon': -1.35, 'lat': 5.08},
    ];

    final americanPorts = [
      {'name': 'Cap-Français', 'lon': -72.20, 'lat': 19.76},
      {'name': 'La Havane', 'lon': -82.37, 'lat': 23.11},
      {'name': 'Kingston', 'lon': -76.79, 'lat': 17.97},
      {'name': 'Salvador da Bahia', 'lon': -38.51, 'lat': -12.97},
      {'name': 'Port-au-Prince', 'lon': -72.34, 'lat': 18.54},
      {'name': 'Charleston', 'lon': -79.93, 'lat': 32.78},
    ];

    final flagsList = ['Portugal', 'Royaume-Uni', 'France', 'Espagne', 'Pays-Bas', 'États-Unis'];
    final vesselNames = [
      'L\'Aurore', 'The Brookes', 'La Concorde', 'São José', 'The Black Joke',
      'Le Prince Noir', 'Nuestra Señora de Regla', 'The Industry', 'L\'Aimable Marthe',
      'The Good Fortune', 'La Marie-Séraphique', 'The Zong', 'The Clotilda'
    ];

    for (int i = 0; i < 45; i++) {
      final ap = africanPorts[rng.nextInt(africanPorts.length)];
      final dp = americanPorts[rng.nextInt(americanPorts.length)];
      final flag = flagsList[rng.nextInt(flagsList.length)];
      final vName = vesselNames[rng.nextInt(vesselNames.length)];
      final year = 1680 + rng.nextInt(180);
      final embarked = 180 + rng.nextInt(400);
      final mortality = 0.08 + rng.nextDouble() * 0.18;
      final disembarked = (embarked * (1 - mortality)).toInt();

      final p0 = _projectCoordinates(ap['lon'] as double, ap['lat'] as double);
      final p2 = _projectCoordinates(dp['lon'] as double, dp['lat'] as double);
      final p1 = Offset((p0.dx + p2.dx) / 2, (p0.dy + p2.dy) / 2 - 25);

      _activeShips.add(TimelapseShip(
        id: 'ship_$i',
        vesselName: vName,
        flag: flag,
        flagColor: _getFlagColor(flag),
        embarkPort: ap['name'] as String,
        disembarkPort: dp['name'] as String,
        year: year,
        embarked: embarked,
        disembarked: disembarked,
        mortality: mortality,
        p0: p0,
        p1: p1,
        p2: p2,
        progress: rng.nextDouble(),
        speed: 0.003 + rng.nextDouble() * 0.005,
      ));
    }
  }

  Offset _projectCoordinates(double lon, double lat) {
    const double width = 600.0;
    const double height = 480.0;
    final x = ((lon - (-95.0)) / (35.0 - (-95.0))) * width;
    final y = height - (((lat - (-30.0)) / (55.0 - (-30.0))) * height);
    return Offset(x.clamp(15.0, width - 15.0), y.clamp(15.0, height - 15.0));
  }

  void _updatePhysics() {
    if (!_isPlaying) return;

    // Progression annuelle du timelapse (comme slavevoyages.org)
    setState(() {
      _currentYear += 0.15 * _playbackSpeed;
      if (_currentYear > _maxYear) {
        _currentYear = _minYear;
      }

      // Faire avancer les navires en mer
      for (final ship in _activeShips) {
        ship.progress += ship.speed * _playbackSpeed;
        if (ship.progress > 1.0) {
          ship.progress = 0.0; // Le navire repart pour un nouveau voyage
        }
      }
    });

    _recalculateStats();
  }

  void _recalculateStats() {
    final progress = (_currentYear - _minYear) / (_maxYear - _minYear);

    // Calcul cumulatif réaliste inspiré des ~12.5M captifs embarqués historiques de SlaveVoyages
    final totalHistoricalEmbarked = 12521400;
    final totalHistoricalDisembarked = 10703600;
    final totalHistoricalVoyages = 36000;

    _cumulatedVoyages = (totalHistoricalVoyages * progress).toInt().clamp(10, totalHistoricalVoyages);
    _cumulatedEmbarked = (totalHistoricalEmbarked * progress).toInt().clamp(100, totalHistoricalEmbarked);
    _cumulatedDisembarked = (totalHistoricalDisembarked * progress).toInt().clamp(80, totalHistoricalDisembarked);

    _flagDistribution['Portugal'] = (_cumulatedDisembarked * 0.46).toInt();
    _flagDistribution['Royaume-Uni'] = (_cumulatedDisembarked * 0.28).toInt();
    _flagDistribution['France'] = (_cumulatedDisembarked * 0.13).toInt();
    _flagDistribution['Espagne'] = (_cumulatedDisembarked * 0.08).toInt();
    _flagDistribution['Pays-Bas'] = (_cumulatedDisembarked * 0.03).toInt();
    _flagDistribution['États-Unis'] = (_cumulatedDisembarked * 0.02).toInt();
  }

  @override
  Widget build(BuildContext context) {
    final filteredShips = _selectedFlagFilter == 'Tous'
        ? _activeShips
        : _activeShips.where((s) => s.flag == _selectedFlagFilter).toList();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('SlaveVoyages • Timelapse', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            Text(
              'Middle Passage Live Simulation (${_currentYear.toInt()})',
              style: const TextStyle(fontSize: 11, color: AppTheme.amberAccent),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(_isPlaying ? Icons.pause : Icons.play_arrow, size: 22, color: AppTheme.amberAccent),
            onPressed: () => setState(() => _isPlaying = !_isPlaying),
          ),
          PopupMenuButton<double>(
            icon: const Icon(Icons.speed, size: 20),
            tooltip: 'Vitesse de simulation',
            onSelected: (s) => setState(() => _playbackSpeed = s),
            itemBuilder: (ctx) => [
              const PopupMenuItem(value: 0.5, child: Text('Vitesse 0.5x')),
              const PopupMenuItem(value: 1.0, child: Text('Vitesse 1.0x (Standard)')),
              const PopupMenuItem(value: 2.0, child: Text('Vitesse 2.0x (Rapide)')),
              const PopupMenuItem(value: 5.0, child: Text('Vitesse 5.0x (Ultra)')),
            ],
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.amberAccent))
          : Column(
              children: [
                // 1. BANDEAU DE STATISTIQUES EN DIRECT (SLAVEVOYAGES TIMELAPSE HUD)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  color: AppTheme.surfaceBg,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildStatColumn('Année', '${_currentYear.toInt()}', AppTheme.amberAccent),
                      _buildStatColumn('Expéditions', _formatNumber(_cumulatedVoyages), AppTheme.cyanAccent),
                      _buildStatColumn('Embarqués', _formatNumber(_cumulatedEmbarked), const Color(0xFFF97316)),
                      _buildStatColumn('Débarqués', _formatNumber(_cumulatedDisembarked), AppTheme.emeraldAccent),
                    ],
                  ),
                ),

                // 2. FILTRES NATIONAUX SLAVEVOYAGES (COLOR CHIPS)
                SizedBox(
                  height: 38,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    scrollDirection: Axis.horizontal,
                    itemCount: _flags.length,
                    separatorBuilder: (context, index) => const SizedBox(width: 8),
                    itemBuilder: (ctx, idx) {
                      final f = _flags[idx];
                      final isSelected = (_selectedFlagFilter == f);
                      final fColor = f == 'Tous' ? AppTheme.amberAccent : _getFlagColor(f);
                      return ChoiceChip(
                        avatar: f == 'Tous' ? null : CircleAvatar(radius: 5, backgroundColor: fColor),
                        label: Text(f, style: TextStyle(fontSize: 11, color: isSelected ? AppTheme.darkBg : Colors.white70)),
                        selected: isSelected,
                        selectedColor: fColor,
                        backgroundColor: AppTheme.cardBg,
                        side: BorderSide(color: isSelected ? fColor : AppTheme.borderCol),
                        onSelected: (val) {
                          setState(() => _selectedFlagFilter = f);
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: 6),

                // 3. CANVAS CARTE TRANSATLANTIQUE AVEC NAVIRES EN MOUVEMENT
                Expanded(
                  child: Stack(
                    children: [
                      InteractiveViewer(
                        boundaryMargin: const EdgeInsets.all(80),
                        minScale: 0.8,
                        maxScale: 3.5,
                        child: GestureDetector(
                          onTapUp: (details) {
                            final tapPos = details.localPosition;
                            // Détection du tap sur un navire en mer
                            for (final s in filteredShips) {
                              if ((s.currentPosition - tapPos).distance < 20) {
                                setState(() {
                                  _inspectedShip = s;
                                });
                                return;
                              }
                            }
                            setState(() {
                              _inspectedShip = null;
                            });
                          },
                          child: CustomPaint(
                            size: const Size(600, 480),
                            painter: SlaveVoyagesTimelapsePainter(
                              ships: filteredShips,
                              selectedShip: _inspectedShip,
                            ),
                          ),
                        ),
                      ),

                      // Carte d'inspection d'un navire cliqué
                      if (_inspectedShip != null)
                        Positioned(
                          bottom: 12,
                          left: 16,
                          right: 16,
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppTheme.cardBg,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: _inspectedShip!.flagColor, width: 1.5),
                              boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 14)],
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        CircleAvatar(radius: 5, backgroundColor: _inspectedShip!.flagColor),
                                        const SizedBox(width: 8),
                                        Text(
                                          _inspectedShip!.vesselName,
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white),
                                        ),
                                      ],
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: _inspectedShip!.flagColor.withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        _inspectedShip!.flag,
                                        style: TextStyle(color: _inspectedShip!.flagColor, fontWeight: FontWeight.bold, fontSize: 11),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    const Icon(Icons.arrow_forward, size: 14, color: AppTheme.cyanAccent),
                                    const SizedBox(width: 6),
                                    Text(
                                      '${_inspectedShip!.embarkPort} ➔ ${_inspectedShip!.disembarkPort}',
                                      style: const TextStyle(fontSize: 13, color: Colors.white70),
                                    ),
                                  ],
                                ),
                                const Divider(color: AppTheme.borderCol, height: 16),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text('Année : ${_inspectedShip!.year}', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                                    Text('Captifs à bord : ${_inspectedShip!.embarked}', style: const TextStyle(color: AppTheme.amberAccent, fontWeight: FontWeight.bold, fontSize: 12)),
                                    Text('Survie : ${_inspectedShip!.disembarked}', style: const TextStyle(color: AppTheme.emeraldAccent, fontWeight: FontWeight.bold, fontSize: 12)),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // 4. TIMELINE SCRUBBER & SLIDER (1514 - 1866)
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                  decoration: const BoxDecoration(
                    color: AppTheme.cardBg,
                    border: Border(top: BorderSide(color: AppTheme.borderCol)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              IconButton(
                                icon: Icon(_isPlaying ? Icons.pause_circle : Icons.play_circle, size: 28, color: AppTheme.amberAccent),
                                onPressed: () => setState(() => _isPlaying = !_isPlaying),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${_currentYear.toInt()}',
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white, fontFamily: 'monospace'),
                              ),
                            ],
                          ),
                          // Raccourcis chronologiques clés de SlaveVoyages
                          Row(
                            children: [
                              _buildMilestone(1619, '1619'),
                              const SizedBox(width: 4),
                              _buildMilestone(1784, '1784'),
                              const SizedBox(width: 4),
                              _buildMilestone(1807, '1807'),
                              const SizedBox(width: 4),
                              _buildMilestone(1860, '1860'),
                            ],
                          ),
                        ],
                      ),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          activeTrackColor: AppTheme.amberAccent,
                          inactiveTrackColor: AppTheme.borderCol,
                          thumbColor: AppTheme.amberAccent,
                          overlayColor: AppTheme.amberAccent.withValues(alpha: 0.2),
                          trackHeight: 3,
                        ),
                        child: Slider(
                          value: _currentYear,
                          min: _minYear,
                          max: _maxYear,
                          onChanged: (val) {
                            setState(() => _currentYear = val);
                            _recalculateStats();
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildStatColumn(String label, String value, Color color) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.white54)),
        const SizedBox(height: 1),
        Text(value, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: color, fontFamily: 'monospace')),
      ],
    );
  }

  Widget _buildMilestone(double year, String label) {
    final isCur = (_currentYear.toInt() == year.toInt());
    return InkWell(
      onTap: () {
        setState(() => _currentYear = year);
        _recalculateStats();
      },
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: isCur ? AppTheme.amberAccent : AppTheme.darkBg,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: AppTheme.borderCol),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: isCur ? AppTheme.darkBg : Colors.white70,
          ),
        ),
      ),
    );
  }

  String _formatNumber(int n) {
    return n.toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]} ');
  }
}

/// Peintre de la Carte SlaveVoyages avec animation des navires
class SlaveVoyagesTimelapsePainter extends CustomPainter {
  final List<TimelapseShip> ships;
  final TimelapseShip? selectedShip;

  SlaveVoyagesTimelapsePainter({
    required this.ships,
    this.selectedShip,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Océan
    final oceanPaint = Paint()..color = const Color(0xFF070A11);
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), oceanPaint);

    // 2. Graticule
    final gridPaint = Paint()
      ..color = const Color(0xFF1E293B).withValues(alpha: 0.5)
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;

    for (int y = 40; y < size.height; y += 50) {
      canvas.drawLine(Offset(0, y.toDouble()), Offset(size.width, y.toDouble()), gridPaint);
    }
    for (int x = 50; x < size.width; x += 60) {
      canvas.drawLine(Offset(x.toDouble(), 0), Offset(x.toDouble(), size.height), gridPaint);
    }

    // 3. Côtes et Continents réalistes
    final landPaint = Paint()
      ..color = const Color(0xFF0F172A)
      ..style = PaintingStyle.fill;

    final coastPaint = Paint()
      ..color = const Color(0xFF334155)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    // AMÉRIQUE DU NORD & CARAÏBES
    final northAmerica = Path()
      ..moveTo(size.width * 0.05, size.height * 0.15)
      ..lineTo(size.width * 0.22, size.height * 0.12)
      ..lineTo(size.width * 0.24, size.height * 0.28)
      ..lineTo(size.width * 0.21, size.height * 0.36)
      ..lineTo(size.width * 0.14, size.height * 0.40)
      ..lineTo(size.width * 0.08, size.height * 0.48)
      ..close();
    canvas.drawPath(northAmerica, landPaint);
    canvas.drawPath(northAmerica, coastPaint);

    // Îles Caraïbes
    final cuba = Path()..addOval(Rect.fromLTWH(size.width * 0.20, size.height * 0.37, 28, 7));
    final hispaniola = Path()..addOval(Rect.fromLTWH(size.width * 0.26, size.height * 0.40, 20, 9));
    final jamaica = Path()..addOval(Rect.fromLTWH(size.width * 0.23, size.height * 0.43, 12, 5));
    canvas.drawPath(cuba, landPaint);
    canvas.drawPath(cuba, coastPaint);
    canvas.drawPath(hispaniola, landPaint);
    canvas.drawPath(hispaniola, coastPaint);
    canvas.drawPath(jamaica, landPaint);
    canvas.drawPath(jamaica, coastPaint);

    // AMÉRIQUE DU SUD (BRÉSIL)
    final southAmerica = Path()
      ..moveTo(size.width * 0.18, size.height * 0.50)
      ..lineTo(size.width * 0.32, size.height * 0.62)
      ..lineTo(size.width * 0.30, size.height * 0.72)
      ..lineTo(size.width * 0.26, size.height * 0.82)
      ..lineTo(size.width * 0.20, size.height * 0.94)
      ..lineTo(size.width * 0.12, size.height * 0.75)
      ..lineTo(size.width * 0.14, size.height * 0.52)
      ..close();
    canvas.drawPath(southAmerica, landPaint);
    canvas.drawPath(southAmerica, coastPaint);

    // EUROPE
    final europe = Path()
      ..moveTo(size.width * 0.58, size.height * 0.06)
      ..lineTo(size.width * 0.65, size.height * 0.05)
      ..lineTo(size.width * 0.64, size.height * 0.15)
      ..lineTo(size.width * 0.57, size.height * 0.22)
      ..lineTo(size.width * 0.55, size.height * 0.16)
      ..close();
    canvas.drawPath(europe, landPaint);
    canvas.drawPath(europe, coastPaint);

    // AFRIQUE OCCIDENTALE & CENTRALE
    final africa = Path()
      ..moveTo(size.width * 0.56, size.height * 0.24)
      ..lineTo(size.width * 0.52, size.height * 0.36)
      ..lineTo(size.width * 0.58, size.height * 0.45)
      ..lineTo(size.width * 0.66, size.height * 0.47)
      ..lineTo(size.width * 0.70, size.height * 0.60)
      ..lineTo(size.width * 0.68, size.height * 0.78)
      ..lineTo(size.width * 0.76, size.height * 0.75)
      ..lineTo(size.width * 0.82, size.height * 0.45)
      ..lineTo(size.width * 0.72, size.height * 0.25)
      ..close();
    canvas.drawPath(africa, landPaint);
    canvas.drawPath(africa, coastPaint);

    // 4. Lignes de flux océaniques estompées (Middle Passage Belts)
    final flowPaint = Paint()
      ..color = const Color(0xFF1E293B).withValues(alpha: 0.3)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    for (final s in ships) {
      final curve = Path()
        ..moveTo(s.p0.dx, s.p0.dy)
        ..quadraticBezierTo(s.p1.dx, s.p1.dy, s.p2.dx, s.p2.dy);
      canvas.drawPath(curve, flowPaint);
    }

    // 5. Dessiner chaque navire en traversée active (Moving Dots / Ships)
    for (final s in ships) {
      final pos = s.currentPosition;
      final isSelected = (selectedShip?.id == s.id);

      // Traîne lumineuse
      final trailPaint = Paint()
        ..color = s.flagColor.withValues(alpha: isSelected ? 0.9 : 0.6)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, isSelected ? 6 : 3);
      canvas.drawCircle(pos, isSelected ? 6.0 : 4.0, trailPaint);

      // Point central du navire
      final shipPaint = Paint()
        ..color = isSelected ? Colors.white : s.flagColor
        ..style = PaintingStyle.fill;
      canvas.drawCircle(pos, isSelected ? 4.0 : 2.5, shipPaint);

      if (isSelected) {
        final ringPaint = Paint()
          ..color = Colors.white
          ..strokeWidth = 1.5
          ..style = PaintingStyle.stroke;
        canvas.drawCircle(pos, 8.0, ringPaint);
      }
    }

    // 6. Ports d'embarquement (Afrique en ambre) et débarquement (Amériques en émeraude)
    final portPaintAfrican = Paint()..color = const Color(0xFFF59E0B);
    final portPaintAmerican = Paint()..color = const Color(0xFF10B981);
    final portStroke = Paint()
      ..color = const Color(0xFF070A11)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    for (final s in ships) {
      canvas.drawCircle(s.p0, 3.5, portPaintAfrican);
      canvas.drawCircle(s.p0, 3.5, portStroke);
      canvas.drawCircle(s.p2, 3.5, portPaintAmerican);
      canvas.drawCircle(s.p2, 3.5, portStroke);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
