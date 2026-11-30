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
  final int durationDays;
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
    required this.durationDays,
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

class _RoutesScreenState extends State<RoutesScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;

  // Contrôles Time-Lapse SlaveVoyages.org (1514 - 1866)
  double _currentYear = 1784;
  bool _isPlaying = true;
  double _playbackSpeed = 1.0; // 1.0x, 2.0x, 5.0x
  final double _minYear = 1514;
  final double _maxYear = 1866;

  // Flotte de navires actifs en mer
  final List<TimelapseShip> _activeShips = [];

  // Filtre par Pavillon
  String _selectedFlagFilter = 'Tous';
  final List<String> _flags = [
    'Tous',
    'Portugal',
    'Royaume-Uni',
    'France',
    'Espagne',
  ];

  // Navire inspecté (sélectionné par défaut : L'Aurore comme dans la maquette Figma)
  TimelapseShip? _inspectedShip;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..addListener(_updatePhysics);
    _animController.repeat();

    _spawnInitialFleet();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  Color _getFlagColor(String flag) {
    switch (flag.toLowerCase()) {
      case 'portugal':
        return AppTheme.flagPortugal; // #16A34A
      case 'royaume-uni':
        return AppTheme.flagUK; // #DC2626
      case 'france':
        return AppTheme.flagFrance; // #2563EB
      case 'espagne':
        return AppTheme.flagSpain; // #F59E0B
      default:
        return AppTheme.crimsonAccent;
    }
  }

  void _spawnInitialFleet() {
    _activeShips.clear();
    final rng = math.Random(1784);

    // Navire vedette Figma : L'Aurore (1784)
    final aurore = TimelapseShip(
      id: 'sv_aurore_1784',
      vesselName: 'L’Aurore (1784)',
      flag: 'Pavillon Français',
      flagColor: AppTheme.flagFrance,
      embarkPort: 'Ouidah (Bénin)',
      disembarkPort: 'Cap-Français (Saint-Domingue)',
      year: 1784,
      embarked: 350,
      disembarked: 308,
      mortality: 12.0,
      durationDays: 62,
      p0: const Offset(420, 240),
      p1: const Offset(280, 160),
      p2: const Offset(120, 160),
      progress: 0.48,
      speed: 0.003,
    );
    _activeShips.add(aurore);
    _inspectedShip = aurore;

    final portsAfrica = [
      {'name': 'Ouidah', 'offset': const Offset(420, 240)},
      {'name': 'Gorée', 'offset': const Offset(340, 190)},
      {'name': 'Bonny', 'offset': const Offset(440, 250)},
      {'name': 'Luanda', 'offset': const Offset(465, 305)},
    ];

    final portsAmerica = [
      {'name': 'Cap-Français', 'offset': const Offset(120, 160)},
      {'name': 'Havana', 'offset': const Offset(80, 145)},
      {'name': 'Kingston', 'offset': const Offset(105, 175)},
      {'name': 'Salvador', 'offset': const Offset(260, 320)},
    ];

    final vesselNames = [
      'La Concorde', 'Príncipe da Beira', 'São João Baptista', 'Lord Ligonier',
      'The Brookes', 'Nuestra Señora', 'Le Vigilant', 'L’Espérance',
      'Minerva', 'Santa Rosa', 'Henrietta Marie', 'Amistad',
      'Zong', 'Neptune', 'La Marie-Séraphique', 'Jupiter', 'Vigilante',
      'San José', 'Nossa Senhora do Rosário', 'Black Prince', 'Queen of Angels',
      'Eagle', 'Dauphin', 'Comte de Forcalquier', 'Vénus', 'L’Africain',
      'Duchesse de Berry', 'Pelican', 'Intrépide'
    ];

    final flagsList = ['Portugal', 'Royaume-Uni', 'France', 'Espagne'];

    // Générer 29 navires supplémentaires pour totaliser 30 navires en transit
    for (int i = 0; i < 29; i++) {
      final pA = portsAfrica[rng.nextInt(portsAfrica.length)];
      final pB = portsAmerica[rng.nextInt(portsAmerica.length)];
      final flag = flagsList[i % flagsList.length];
      final p0 = pA['offset'] as Offset;
      final p2 = pB['offset'] as Offset;
      final midX = (p0.dx + p2.dx) / 2 + (rng.nextDouble() - 0.5) * 40;
      final midY = (p0.dy + p2.dy) / 2 - 20 - rng.nextDouble() * 30;

      final embarked = 200 + rng.nextInt(350);
      final mortRate = (8.0 + rng.nextDouble() * 14.0);
      final disembarked = (embarked * (1.0 - mortRate / 100.0)).round();

      _activeShips.add(
        TimelapseShip(
          id: 'vessel_$i',
          vesselName: '${vesselNames[i % vesselNames.length]} (${1770 + rng.nextInt(25)})',
          flag: 'Pavillon $flag',
          flagColor: _getFlagColor(flag),
          embarkPort: pA['name'] as String,
          disembarkPort: pB['name'] as String,
          year: 1784,
          embarked: embarked,
          disembarked: disembarked,
          mortality: double.parse(mortRate.toStringAsFixed(1)),
          durationDays: 45 + rng.nextInt(40),
          p0: p0,
          p1: Offset(midX, midY),
          p2: p2,
          progress: rng.nextDouble(),
          speed: 0.0018 + rng.nextDouble() * 0.0025,
        ),
      );
    }
  }

  void _updatePhysics() {
    if (!_isPlaying) return;

    setState(() {
      _currentYear += (0.015 * _playbackSpeed);
      if (_currentYear > _maxYear) {
        _currentYear = _minYear;
      }

      for (final ship in _activeShips) {
        ship.progress += (ship.speed * _playbackSpeed);
        if (ship.progress > 1.0) {
          ship.progress = 0.0;
        }
      }
    });
  }

  List<TimelapseShip> get _filteredShips {
    if (_selectedFlagFilter == 'Tous') return _activeShips;
    return _activeShips
        .where((s) => s.flag.toLowerCase().contains(_selectedFlagFilter.toLowerCase()))
        .toList();
  }

  int get _expeditionsCount => (27705 * (_currentYear - 1514) / (1866 - 1514)).round().clamp(120, 36110);
  int get _embarkedCount => (9636497 * (_currentYear - 1514) / (1866 - 1514)).round().clamp(40000, 12521336);
  int get _disembarkedCount => (8237514 * (_currentYear - 1514) / (1866 - 1514)).round().clamp(32000, 10700000);

  String _formatNumber(int n) {
    return n.toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]} ');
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
            // 1. Editorial Header (Figma 2:13)
            const Text(
              'SlaveVoyages • Timelapse',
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
              'Simulation du Middle Passage en Temps Réel',
              style: TextStyle(
                fontSize: 11,
                color: AppTheme.inkSecondary,
                letterSpacing: -0.1,
              ),
            ),
            const SizedBox(height: 12),

            // 2. Live Archival Tally (Figma 2:182)
            Container(
              height: 66,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.whiteBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderCol, width: 1.0),
              ),
              child: Row(
                children: [
                  // ANNÉE
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          'ANNÉE',
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.inkSecondary,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${_currentYear.toInt()}',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.crimsonAccent,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(width: 1, height: 36, color: AppTheme.borderCol),
                  const SizedBox(width: 8),

                  // EXPÉDITIONS
                  Expanded(
                    flex: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          'EXPÉDITIONS',
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.inkSecondary,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _formatNumber(_expeditionsCount),
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.inkPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(width: 1, height: 36, color: AppTheme.borderCol),
                  const SizedBox(width: 8),

                  // CAPTIFS EMBARQUÉS
                  Expanded(
                    flex: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          'CAPTIFS\nEMBARQUÉS',
                          style: TextStyle(
                            fontSize: 7.5,
                            height: 1.1,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.inkSecondary,
                            letterSpacing: 0.3,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _formatNumber(_embarkedCount),
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.inkPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(width: 1, height: 36, color: AppTheme.borderCol),
                  const SizedBox(width: 8),

                  // SURVIVANTS DÉBARQUÉS
                  Expanded(
                    flex: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          'SURVIVANTS\nDÉBARQUÉS',
                          style: TextStyle(
                            fontSize: 7.5,
                            height: 1.1,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.inkSecondary,
                            letterSpacing: 0.3,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _formatNumber(_disembarkedCount),
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.inkPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // 3. National Carrier Filters (Figma 2:195)
            SizedBox(
              height: 28,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _flags.length,
                separatorBuilder: (context, index) => const SizedBox(width: 6),
                itemBuilder: (ctx, idx) {
                  final flag = _flags[idx];
                  final isSelected = (_selectedFlagFilter == flag);
                  final dotColor = flag == 'Tous' ? Colors.transparent : _getFlagColor(flag);

                  return InkWell(
                    onTap: () {
                      setState(() => _selectedFlagFilter = flag);
                    },
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      height: 28,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: isSelected ? AppTheme.crimsonAccent : AppTheme.whiteBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isSelected ? AppTheme.crimsonAccent : AppTheme.borderCol,
                          width: 1.0,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (flag != 'Tous') ...[
                            Container(
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(
                                color: isSelected ? Colors.white : dotColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                          ],
                          Text(
                            flag,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: isSelected ? Colors.white : AppTheme.inkSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),

            // 4. Atlantic Basin · Voyage Flow Map (Figma 2:210)
            Container(
              height: 260,
              decoration: BoxDecoration(
                color: AppTheme.surfaceBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderCol, width: 1.0),
              ),
              child: LayoutBuilder(
                builder: (ctx, constraints) {
                  final mapW = constraints.maxWidth;
                  final mapH = constraints.maxHeight;

                  return Stack(
                    children: [
                      // Vector Cartography & Animated Vessels
                      GestureDetector(
                        onTapUp: (details) {
                          final tapPos = details.localPosition;
                          for (final s in _filteredShips) {
                            final scaleX = mapW / 550.0;
                            final scaleY = mapH / 360.0;
                            final shipPos = Offset(s.currentPosition.dx * scaleX, s.currentPosition.dy * scaleY);
                            if ((shipPos - tapPos).distance < 24) {
                              setState(() => _inspectedShip = s);
                              return;
                            }
                          }
                        },
                        child: CustomPaint(
                          size: Size(mapW, mapH),
                          painter: AtlanticFlowMapPainter(
                            ships: _filteredShips,
                            selectedShip: _inspectedShip,
                          ),
                        ),
                      ),

                  // Overlay Playback Controls (Figma 2:287)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Play/Pause button
                        InkWell(
                          onTap: () => setState(() => _isPlaying = !_isPlaying),
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            width: 34,
                            height: 26,
                            decoration: BoxDecoration(
                              color: AppTheme.crimsonAccent,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              _isPlaying ? 'Ⅱ' : '▶',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        // Speed dropdown button
                        PopupMenuButton<double>(
                          tooltip: 'Vitesse de lecture',
                          onSelected: (val) => setState(() => _playbackSpeed = val),
                          itemBuilder: (ctx) => [
                            const PopupMenuItem(value: 0.5, child: Text('0.5x')),
                            const PopupMenuItem(value: 1.0, child: Text('1.0x (Normal)')),
                            const PopupMenuItem(value: 2.0, child: Text('2.0x (Rapide)')),
                            const PopupMenuItem(value: 5.0, child: Text('5.0x (Accéléré)')),
                          ],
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
                              '${_playbackSpeed.toStringAsFixed(1)}x ⌄',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.inkPrimary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Bottom counter label
                  Positioned(
                    bottom: 8,
                    left: 10,
                    child: Text(
                      '${_filteredShips.length} navires en transit',
                      style: const TextStyle(
                        fontSize: 8,
                        color: AppTheme.inkSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
            const SizedBox(height: 10),

            // 5. Selected Voyage Card · L'Aurore (Figma 2:293)
            if (_inspectedShip != null) ...[
              Container(
                height: 128,
                decoration: BoxDecoration(
                  color: AppTheme.whiteBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.borderCol, width: 1.0),
                ),
                child: Stack(
                  children: [
                    // Crimson archival seal (Figma 2:294 : 3px top seal)
                    Positioned(
                      top: 0,
                      left: 12,
                      right: 12,
                      child: Container(
                        height: 3,
                        decoration: BoxDecoration(
                          color: AppTheme.crimsonAccent,
                          borderRadius: BorderRadius.circular(1.5),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Vessel and flag row
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                _inspectedShip!.vesselName,
                                style: const TextStyle(
                                  fontFamily: 'serif',
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.inkPrimary,
                                  letterSpacing: -0.2,
                                ),
                              ),
                              Container(
                                height: 23,
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                decoration: BoxDecoration(
                                  color: AppTheme.surfaceBg,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  _inspectedShip!.flag,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.inkSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          // Port route
                          Text(
                            '${_inspectedShip!.embarkPort} → ${_inspectedShip!.disembarkPort}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppTheme.inkSecondary,
                            ),
                          ),
                          const Spacer(),
                          // 4 metrics columns
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              _buildMetricItem('Embarqués', '${_inspectedShip!.embarked}', AppTheme.inkPrimary),
                              _buildMetricItem('Débarqués', '${_inspectedShip!.disembarked}', AppTheme.inkPrimary),
                              _buildMetricItem('Mortalité', '${_inspectedShip!.mortality}%', AppTheme.crimsonAccent),
                              _buildMetricItem('Durée', '${_inspectedShip!.durationDays} jours', AppTheme.inkPrimary),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],

            // 6. Historical Timeline · 1514–1866 (Figma 2:313)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  // Year range and selected year
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      const Text(
                        '1514',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10,
                          color: AppTheme.inkMuted,
                        ),
                      ),
                      Text(
                        '${_currentYear.toInt()}',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.crimsonAccent,
                        ),
                      ),
                      const Text(
                        '1866',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10,
                          color: AppTheme.inkMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),

                  // Scrubber slider
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      activeTrackColor: AppTheme.crimsonAccent,
                      inactiveTrackColor: AppTheme.borderCol,
                      thumbColor: AppTheme.crimsonAccent,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                      overlayColor: AppTheme.crimsonAccent.withValues(alpha: 0.15),
                      overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                    ),
                    child: Slider(
                      value: _currentYear,
                      min: _minYear,
                      max: _maxYear,
                      onChanged: (val) {
                        setState(() => _currentYear = val);
                      },
                    ),
                  ),

                  // Milestone shortcuts (Figma 2:322)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildMilestoneChip(1619, '1619 Virginie'),
                      _buildMilestoneChip(1784, '1784 Apogée'),
                      _buildMilestoneChip(1807, '1807 Abolition'),
                      _buildMilestoneChip(1860, '1860 Clotilda'),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricItem(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 9,
            color: AppTheme.inkSecondary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildMilestoneChip(double year, String label) {
    final isActive = (_currentYear.toInt() >= year.toInt() - 5 && _currentYear.toInt() <= year.toInt() + 5);

    return InkWell(
      onTap: () {
        setState(() => _currentYear = year);
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: isActive ? AppTheme.crimsonBadge : AppTheme.surfaceBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isActive ? AppTheme.crimsonAccent.withValues(alpha: 0.3) : AppTheme.borderCol,
            width: 1.0,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 8.5,
            fontWeight: FontWeight.w600,
            color: isActive ? AppTheme.crimsonAccent : AppTheme.inkSecondary,
          ),
        ),
      ),
    );
  }
}

/// Peintre vectoriel cartographique de l'Atlantique en mode Muséal (Blanc Alabaster & Rouge Cassé)
class AtlanticFlowMapPainter extends CustomPainter {
  final List<TimelapseShip> ships;
  final TimelapseShip? selectedShip;

  AtlanticFlowMapPainter({
    required this.ships,
    this.selectedShip,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final scaleX = size.width / 550.0;
    final scaleY = size.height / 360.0;

    // 1. Graticule Cartographique (lignes méridiennes et parallèles douces)
    final gridPaint = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..strokeWidth = 0.7
      ..style = PaintingStyle.stroke;

    for (double x = 40; x < size.width; x += 60) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 30; y < size.height; y += 45) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // 2. Continents Stylisés (Tons Muséaux Alabaster Chaud)
    final landPaint = Paint()
      ..color = const Color(0xFFE9ECEF)
      ..style = PaintingStyle.fill;

    final coastPaint = Paint()
      ..color = const Color(0xFFCBD5E1)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    // AMÉRIQUE DU NORD & CARAÏBES
    final northAmerica = Path()
      ..moveTo(20 * scaleX, 40 * scaleY)
      ..lineTo(110 * scaleX, 30 * scaleY)
      ..lineTo(125 * scaleX, 100 * scaleY)
      ..lineTo(95 * scaleX, 130 * scaleY)
      ..lineTo(60 * scaleX, 140 * scaleY)
      ..lineTo(35 * scaleX, 170 * scaleY)
      ..close();
    canvas.drawPath(northAmerica, landPaint);
    canvas.drawPath(northAmerica, coastPaint);

    // Îles Caraïbes
    final cuba = Path()..addOval(Rect.fromLTWH(75 * scaleX, 135 * scaleY, 24 * scaleX, 6 * scaleY));
    final hispaniola = Path()..addOval(Rect.fromLTWH(115 * scaleX, 150 * scaleY, 18 * scaleX, 7 * scaleY));
    canvas.drawPath(cuba, landPaint);
    canvas.drawPath(cuba, coastPaint);
    canvas.drawPath(hispaniola, landPaint);
    canvas.drawPath(hispaniola, coastPaint);

    // AMÉRIQUE DU SUD (BRÉSIL)
    final southAmerica = Path()
      ..moveTo(80 * scaleX, 185 * scaleY)
      ..lineTo(170 * scaleX, 230 * scaleY)
      ..lineTo(160 * scaleX, 280 * scaleY)
      ..lineTo(130 * scaleX, 330 * scaleY)
      ..lineTo(85 * scaleX, 350 * scaleY)
      ..lineTo(55 * scaleX, 270 * scaleY)
      ..close();
    canvas.drawPath(southAmerica, landPaint);
    canvas.drawPath(southAmerica, coastPaint);

    // AFRIQUE OCCIDENTALE ET CENTRALE
    final africa = Path()
      ..moveTo(330 * scaleX, 100 * scaleY)
      ..lineTo(310 * scaleX, 150 * scaleY)
      ..lineTo(350 * scaleX, 190 * scaleY)
      ..lineTo(420 * scaleX, 200 * scaleY)
      ..lineTo(440 * scaleX, 250 * scaleY)
      ..lineTo(430 * scaleX, 320 * scaleY)
      ..lineTo(490 * scaleX, 310 * scaleY)
      ..lineTo(515 * scaleX, 200 * scaleY)
      ..lineTo(440 * scaleX, 110 * scaleY)
      ..close();
    canvas.drawPath(africa, landPaint);
    canvas.drawPath(africa, coastPaint);

    // 3. Label "OCÉAN ATLANTIQUE"
    final textPainter = TextPainter(
      text: const TextSpan(
        text: 'OCÉAN ATLANTIQUE',
        style: TextStyle(
          fontSize: 8,
          fontWeight: FontWeight.w600,
          color: Color(0xFF94A3B8),
          letterSpacing: 2.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(
      canvas,
      Offset((size.width - textPainter.width) / 2, size.height * 0.72),
    );

    // 4. Lignes de navigation (Middle Passage arcs)
    final arcPaint = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..strokeWidth = 0.9
      ..style = PaintingStyle.stroke;

    for (final s in ships) {
      final curve = Path()
        ..moveTo(s.p0.dx * scaleX, s.p0.dy * scaleY)
        ..quadraticBezierTo(s.p1.dx * scaleX, s.p1.dy * scaleY, s.p2.dx * scaleX, s.p2.dy * scaleY);
      canvas.drawPath(curve, arcPaint);
    }

    // 5. Ports historiques
    final ports = [
      {'name': 'Ouidah', 'offset': Offset(420 * scaleX, 240 * scaleY)},
      {'name': 'Gorée', 'offset': Offset(340 * scaleX, 190 * scaleY)},
      {'name': 'Bonny', 'offset': Offset(440 * scaleX, 250 * scaleY)},
      {'name': 'Luanda', 'offset': Offset(465 * scaleX, 305 * scaleY)},
      {'name': 'Cap-Français', 'offset': Offset(120 * scaleX, 160 * scaleY)},
      {'name': 'Havana', 'offset': Offset(80 * scaleX, 145 * scaleY)},
      {'name': 'Kingston', 'offset': Offset(105 * scaleX, 175 * scaleY)},
      {'name': 'Salvador', 'offset': Offset(260 * scaleX, 320 * scaleY)},
    ];

    final portDotPaint = Paint()
      ..color = const Color(0xFF475569)
      ..style = PaintingStyle.fill;

    for (final p in ports) {
      final pos = p['offset'] as Offset;
      canvas.drawCircle(pos, 2.5, portDotPaint);

      final labelPainter = TextPainter(
        text: TextSpan(
          text: p['name'] as String,
          style: const TextStyle(
            fontSize: 7.5,
            color: Color(0xFF475569),
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      labelPainter.paint(canvas, Offset(pos.dx + 4, pos.dy - 4));
    }

    // 6. Navires en transit (moving dots)
    for (final s in ships) {
      final rawPos = s.currentPosition;
      final pos = Offset(rawPos.dx * scaleX, rawPos.dy * scaleY);
      final isSelected = (selectedShip?.id == s.id);

      if (isSelected) {
        // Selected L'Aurore focus ring (Figma 2:268 : 16px focus ring + 6px dot)
        final ringPaint = Paint()
          ..color = AppTheme.crimsonAccent.withValues(alpha: 0.3)
          ..strokeWidth = 2.0
          ..style = PaintingStyle.stroke;
        canvas.drawCircle(pos, 8.0, ringPaint);

        final haloPaint = Paint()
          ..color = AppTheme.crimsonAccent.withValues(alpha: 0.15)
          ..style = PaintingStyle.fill;
        canvas.drawCircle(pos, 8.0, haloPaint);

        final dotPaint = Paint()
          ..color = AppTheme.crimsonAccent
          ..style = PaintingStyle.fill;
        canvas.drawCircle(pos, 3.5, dotPaint);
      } else {
        final shipPaint = Paint()
          ..color = s.flagColor
          ..style = PaintingStyle.fill;
        canvas.drawCircle(pos, 2.2, shipPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
