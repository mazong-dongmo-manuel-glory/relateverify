import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'explorer/explorer_screen.dart';
import 'graph/graph_screen.dart';
import 'graphrag/graphrag_screen.dart';
import 'names/names_screen.dart';
import 'routes/routes_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 1; // Start on Routes (Timelapse) like Screen 01 in Figma
  String? _forwardedClaim;

  final List<_DestinationItem> _destinations = const [
    _DestinationItem(label: 'Voyages', icon: Icons.explore_outlined, activeIcon: Icons.explore),
    _DestinationItem(label: 'Routes', icon: Icons.route_outlined, activeIcon: Icons.route),
    _DestinationItem(label: 'Noms', icon: Icons.people_outline, activeIcon: Icons.people),
    _DestinationItem(label: 'GraphRAG', icon: Icons.verified_user_outlined, activeIcon: Icons.verified_user),
    _DestinationItem(label: 'Graphe', icon: Icons.hub_outlined, activeIcon: Icons.hub),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.whiteBg,
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: _currentIndex,
          children: [
            ExplorerScreen(
              onVerifyClaim: (claim) {
                setState(() {
                  _forwardedClaim = claim;
                  _currentIndex = 3;
                });
              },
            ),
            RoutesScreen(
              onNavigateToPortVoyages: (port) {
                setState(() {
                  _currentIndex = 0;
                });
              },
            ),
            NamesScreen(
              onAskGraphRAG: (name) {
                setState(() {
                  _forwardedClaim = 'Qui était $name et quel navire a-t-il côtoyé ?';
                  _currentIndex = 3;
                });
              },
            ),
            GraphRAGScreen(initialQuery: _forwardedClaim),
            const GraphScreen(),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppTheme.whiteBg,
          border: Border(
            top: BorderSide(color: AppTheme.borderCol, width: 1.0),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 60,
            child: Row(
              children: List.generate(_destinations.length, (idx) {
                final item = _destinations[idx];
                final isSelected = _currentIndex == idx;
                return Expanded(
                  child: InkWell(
                    onTap: () {
                      setState(() {
                        _currentIndex = idx;
                        if (idx != 3) _forwardedClaim = null;
                      });
                    },
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        // Active crimson destination indicator (Figma: w: 22px, h: 3px, rounded 2px at top)
                        if (isSelected)
                          Positioned(
                            top: 0,
                            child: Container(
                              width: 22,
                              height: 3,
                              decoration: BoxDecoration(
                                color: AppTheme.crimsonAccent,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(height: 3),
                            Icon(
                              isSelected ? item.activeIcon : item.icon,
                              size: 21,
                              color: isSelected ? AppTheme.crimsonAccent : AppTheme.inkMuted,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              item.label,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                color: isSelected ? AppTheme.crimsonAccent : AppTheme.inkMuted,
                                letterSpacing: -0.1,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

class _DestinationItem {
  final String label;
  final IconData icon;
  final IconData activeIcon;

  const _DestinationItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });
}
