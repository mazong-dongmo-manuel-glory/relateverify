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
  int _currentIndex = 0;
  String? _forwardedClaim;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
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
          const RoutesScreen(),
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
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppTheme.borderCol, width: 1)),
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: (idx) {
            setState(() {
              _currentIndex = idx;
              if (idx != 3) _forwardedClaim = null;
            });
          },
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.explore_outlined),
              activeIcon: Icon(Icons.explore),
              label: 'Voyages',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.map_outlined),
              activeIcon: Icon(Icons.map),
              label: 'Routes',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.people_alt_outlined),
              activeIcon: Icon(Icons.people_alt),
              label: 'Noms',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.auto_awesome_outlined),
              activeIcon: Icon(Icons.auto_awesome),
              label: 'GraphRAG',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.hub_outlined),
              activeIcon: Icon(Icons.hub),
              label: 'Graphe',
            ),
          ],
        ),
      ),
    );
  }
}
