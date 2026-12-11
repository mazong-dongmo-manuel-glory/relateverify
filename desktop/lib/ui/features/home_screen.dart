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
  int _currentIndex = 1; // Start on Routes (Timelapse)

  /// Workspaces opened so far. A workspace is built — and queries the
  /// archives — on its first visit, then stays alive in the stack.
  final Set<int> _visited = {1};
  String? _forwardedClaim;
  GraphFocus? _graphFocus;
  int _graphToken = 0;

  final List<_DestinationItem> _destinations = const [
    _DestinationItem(
      label: 'Voyages',
      subtitle: 'Traversées documentées, 1514–1866',
      icon: Icons.explore_outlined,
      activeIcon: Icons.explore,
    ),
    _DestinationItem(
      label: 'Routes maritimes',
      subtitle: 'Ports d’Afrique, des Amériques et d’Europe',
      icon: Icons.route_outlined,
      activeIcon: Icons.route,
    ),
    _DestinationItem(
      label: 'Personnes',
      subtitle: 'Noms et parcours documentés',
      icon: Icons.people_outline,
      activeIcon: Icons.people,
    ),
    _DestinationItem(
      label: 'Assistant historique',
      subtitle: 'Questions et vérification des sources',
      icon: Icons.menu_book_outlined,
      activeIcon: Icons.menu_book,
    ),
    _DestinationItem(
      label: 'Liens historiques',
      subtitle: 'Personnes, navires, voyages et lieux',
      icon: Icons.account_tree_outlined,
      activeIcon: Icons.account_tree,
    ),
  ];

  void _selectIndex(int idx) {
    setState(() {
      _currentIndex = idx;
      if (idx != 3) _forwardedClaim = null;
    });
  }

  void _openGraph(String label, {String? nodeId}) {
    final query = label.trim();
    if (query.isEmpty && (nodeId == null || nodeId.trim().isEmpty)) return;
    setState(() {
      _graphToken += 1;
      _graphFocus = GraphFocus(
        token: _graphToken,
        query: query.isEmpty ? nodeId!.trim() : query,
        nodeId: nodeId,
      );
      _currentIndex = 4;
    });
  }

  Widget _buildContentStack() {
    _visited.add(_currentIndex);
    final screens = <Widget>[
      ExplorerScreen(
        onVerifyClaim: (claim) {
          setState(() {
            _forwardedClaim = claim;
            _currentIndex = 3;
          });
        },
        onOpenGraph: _openGraph,
      ),
      RoutesScreen(onExplorePlaceLinks: (place) => _openGraph(place)),
      NamesScreen(onOpenGraph: _openGraph),
      GraphRAGScreen(initialQuery: _forwardedClaim, onOpenEntity: _openGraph),
      GraphScreen(focus: _graphFocus),
    ];
    return IndexedStack(
      index: _currentIndex,
      children: [
        for (var i = 0; i < screens.length; i++)
          _visited.contains(i) ? screens[i] : const SizedBox.shrink(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWideDesktop = constraints.maxWidth >= 820;

        if (isWideDesktop) {
          return Scaffold(
            backgroundColor: AppTheme.whiteBg,
            body: Row(
              children: [
                _buildDesktopSidebar(),
                Expanded(child: _buildContentStack()),
              ],
            ),
          );
        }

        return Scaffold(
          backgroundColor: AppTheme.whiteBg,
          body: _buildContentStack(),
          bottomNavigationBar: _buildCompactBottomBar(),
        );
      },
    );
  }

  Widget _buildDesktopSidebar() {
    return Container(
      width: 252,
      decoration: const BoxDecoration(
        color: AppTheme.surfaceBg,
        border: Border(
          right: BorderSide(color: AppTheme.borderCol, width: 1.0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 22, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: AppTheme.crimsonAccent,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: const Icon(
                        Icons.account_balance,
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'RelateVerify',
                        style: TextStyle(
                          fontFamily: 'serif',
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.inkPrimary,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Voyages, personnes et archives',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppTheme.borderCol),
          const SizedBox(height: 10),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              itemCount: _destinations.length,
              itemBuilder: (context, idx) {
                final item = _destinations[idx];
                final isSelected = _currentIndex == idx;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(9),
                    onTap: () => _selectIndex(idx),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(
                          color: isSelected
                              ? AppTheme.borderCol
                              : Colors.transparent,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isSelected ? item.activeIcon : item.icon,
                            size: 19,
                            color: isSelected
                                ? AppTheme.crimsonAccent
                                : AppTheme.inkSecondary,
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.label,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    color: isSelected
                                        ? AppTheme.crimsonAccent
                                        : AppTheme.inkPrimary,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  item.subtitle.trim(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: AppTheme.inkMuted,
                                  ),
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
          const Divider(height: 1, color: AppTheme.borderCol),
          const Padding(
            padding: EdgeInsets.all(14),
            child: Text(
              'Sources : SlaveVoyages et African Names Database',
              style: TextStyle(
                fontSize: 10,
                color: AppTheme.inkMuted,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactBottomBar() {
    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.whiteBg,
        border: Border(top: BorderSide(color: AppTheme.borderCol, width: 1.0)),
      ),
      child: SizedBox(
        height: 58,
        child: Row(
          children: List.generate(_destinations.length, (idx) {
            final item = _destinations[idx];
            final isSelected = _currentIndex == idx;
            return Expanded(
              child: InkWell(
                onTap: () => _selectIndex(idx),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      isSelected ? item.activeIcon : item.icon,
                      size: 20,
                      color: isSelected
                          ? AppTheme.crimsonAccent
                          : AppTheme.inkMuted,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.label.split(' ').first,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.w500,
                        color: isSelected
                            ? AppTheme.crimsonAccent
                            : AppTheme.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

class _DestinationItem {
  final String label;
  final String subtitle;
  final IconData icon;
  final IconData activeIcon;

  const _DestinationItem({
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.activeIcon,
  });
}
