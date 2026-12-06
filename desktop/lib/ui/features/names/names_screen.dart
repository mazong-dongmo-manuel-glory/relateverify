import 'package:flutter/material.dart';

import '../../../data/models/graphrag.dart';
import '../../../data/models/person.dart';
import '../../../data/services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../presentation/public_labels.dart';
import '../../presentation/result_pager.dart';

class NamesScreen extends StatefulWidget {
  final Function(String name)? onAskGraphRAG;

  const NamesScreen({super.key, this.onAskGraphRAG});

  @override
  State<NamesScreen> createState() => _NamesScreenState();
}

class _NamesScreenState extends State<NamesScreen> {
  final ApiService _api = ApiService();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<Person> _persons = [];
  int _totalPersons = 0;
  bool _isLoading = true;
  String? _notice;
  bool _hasSearchText = false;
  String _appliedSearch = '';
  int _page = 1;
  static const int _pageSize = 50;

  /// Identifies the latest request so a slower, older one is ignored.
  int _requestSeq = 0;

  // Roles and origins use the values present in the archives. Origins are the
  // labels written in the registers (Lucumi, Carabali, Gangá…), not modern
  // ethnonyms, which those registers do not use.
  static const List<_PersonFilter> _filters = [
    _PersonFilter('Tous'),
    _PersonFilter('Personnes libérées', role: 'liberated_african'),
    _PersonFilter(
      'Parcours détaillés',
      role: 'abolitionist_author,survivor_narrator,rebel_leader',
    ),
    _PersonFilter('Capitaines', role: 'captain'),
    _PersonFilter('Armateurs', role: 'owner'),
    _PersonFilter('Lucumi', ethnonym: 'Lucumi'),
    _PersonFilter('Congo', ethnonym: 'Congo'),
    _PersonFilter('Carabali', ethnonym: 'Carabali'),
    _PersonFilter('Mandinga', ethnonym: 'Mandinga'),
    _PersonFilter('Gangá', ethnonym: 'Gangá'),
    _PersonFilter('Mina', ethnonym: 'Mina'),
    _PersonFilter('Arará', ethnonym: 'Arará'),
  ];
  _PersonFilter _selectedFilter = _filters.first;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchTextChanged);
    _loadPersons();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // Keeps the clear button in step with the field's content.
  void _onSearchTextChanged() {
    final hasText = _searchController.text.isNotEmpty;
    if (hasText != _hasSearchText) setState(() => _hasSearchText = hasText);
  }

  Future<void> _loadPersons({bool reset = true}) async {
    if (reset) _page = 1;
    final request = ++_requestSeq;
    setState(() {
      _isLoading = true;
      _notice = null;
    });
    final search = _searchController.text.trim();
    try {
      final res = await _api.getPersons(
        search: search,
        role: _selectedFilter.role,
        ethnonym: _selectedFilter.ethnonym,
        limit: _pageSize,
        offset: (_page - 1) * _pageSize,
      );
      if (!mounted || request != _requestSeq) return;
      setState(() {
        _persons = res.persons;
        _totalPersons = res.total;
        _appliedSearch = search;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted || request != _requestSeq) return;
      setState(() {
        _persons = [];
        _isLoading = false;
        _notice = 'Les notices ne sont pas disponibles pour le moment.';
      });
    }
  }

  void _goToPage(int page) {
    _page = page;
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
    _loadPersons(reset: false);
  }

  bool _isVoyageActor(Person p) => p.role == 'captain' || p.role == 'owner';

  Future<GraphNeighborhood> _loadConnections(
    String name,
    Person? person,
  ) async {
    if (person != null) {
      try {
        final byId = await _api.expandGraph(person.id);
        if (byId.nodes.isNotEmpty && byId.edges.isNotEmpty) return byId;
      } catch (_) {}
      if (person.voyageId.isNotEmpty) {
        final byVoyage = await _api.searchGraph(person.voyageId, limit: 40);
        if (byVoyage.nodes.isNotEmpty) return byVoyage;
      }
    }
    return _api.searchGraph(name, limit: 40);
  }

  Future<void> _showConnections(String name, {Person? person}) async {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: AppTheme.whiteBg,
        child: SizedBox(
          width: 560,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: FutureBuilder(
              future: _loadConnections(name, person),
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const SizedBox(
                    height: 180,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final graph = snapshot.data;
                if (snapshot.hasError || graph == null || graph.nodes.isEmpty) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                          fontFamily: 'serif',
                          fontSize: 22,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Aucun lien supplémentaire n’a été retrouvé pour ce nom dans les archives consultées.',
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          if (widget.onAskGraphRAG != null)
                            TextButton.icon(
                              onPressed: () {
                                Navigator.pop(dialogContext);
                                widget.onAskGraphRAG!(name);
                              },
                              icon: const Icon(Icons.hub_outlined, size: 16),
                              label: const Text('Explorer avec le graphe'),
                            )
                          else
                            const SizedBox.shrink(),
                          TextButton(
                            onPressed: () => Navigator.pop(dialogContext),
                            child: const Text('Fermer'),
                          ),
                        ],
                      ),
                    ],
                  );
                }
                final nodesById = {
                  for (final node in graph.nodes) node.id: node,
                };
                final rootId = graph.nodes.first.id;
                final linked = graph.nodes
                    .where((node) => node.id != rootId)
                    .toList();
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontFamily: 'serif',
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (person != null &&
                        (person.shipName.isNotEmpty ||
                            person.voyageId.isNotEmpty ||
                            person.originEthnonym.isNotEmpty ||
                            person.age > 0)) ...[
                      const SizedBox(height: 5),
                      Text(
                        [
                          if (person.originEthnonym.isNotEmpty)
                            'Origine mentionnée : ${PublicLabels.origin(person.originEthnonym)}',
                          if (person.age > 0) 'Âge indiqué : ${person.age} ans',
                          if (person.shipName.isNotEmpty)
                            'Navire : ${PublicLabels.vessel(person.shipName)}',
                          if (person.voyageId.isNotEmpty)
                            'Voyage : ${person.voyageId}',
                        ].join('\n'),
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.inkSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      '${graph.edges.length} liens documentés • ${graph.nodes.length} notices associées',
                      style: const TextStyle(
                        color: AppTheme.inkSecondary,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 14),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 520),
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final edge in graph.edges) ...[
                              Builder(
                                builder: (_) {
                                  final a = nodesById[edge.source];
                                  final b = nodesById[edge.target];
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            a?.name ?? edge.source,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                          child: Text(
                                            PublicLabels.relation(edge.label),
                                            style: const TextStyle(
                                              color: AppTheme.crimsonAccent,
                                              fontSize: 10,
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          child: Text(
                                            b?.name ?? edge.target,
                                            textAlign: TextAlign.right,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ],
                            const Divider(),
                            for (final node in linked) ...[
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(
                                  node.label.toLowerCase().contains('vessel')
                                      ? Icons.directions_boat
                                      : node.label.toLowerCase().contains(
                                          'voyage',
                                        )
                                      ? Icons.route
                                      : Icons.person_outline,
                                  color: AppTheme.crimsonAccent,
                                ),
                                title: Text(
                                  node.name,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  '${PublicLabels.entityType(node.label)}${node.details.entries.where((e) => e.value != null && e.value.toString().isNotEmpty && !RegExp(r'(id|uuid|element|latitude|longitude|point)', caseSensitive: false).hasMatch(e.key)).take(3).map((e) => ' • ${_detailLabel(e.key)} : ${_detailValue(e.key, e.value)}').join()}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        child: const Text('Fermer'),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  String _formatCount(int n) {
    return n.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]} ',
    );
  }

  String _detailLabel(String key) {
    switch (key.toLowerCase()) {
      case 'flag':
        return 'Pavillon';
      case 'name':
        return 'Nom';
      case 'shipname':
        return 'Navire';
      case 'yearam':
      case 'yeardep':
        return 'Année';
      case 'ethnonym':
        return 'Origine mentionnée';
      case 'title':
        return 'Titre du document';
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

  String _detailValue(String key, Object? value) {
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
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Editorial Header (Figma 2:103)
            const Text(
              'Personnes et parcours',
              style: TextStyle(
                fontFamily: 'serif',
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: AppTheme.inkPrimary,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              _totalPersons > 0
                  ? '${_formatCount(_totalPersons)} ${_selectedFilter == _filters.first && _appliedSearch.isEmpty ? 'personnes nommées dans les archives' : 'notices correspondent à cette sélection'}'
                  : 'Des parcours individuels préservés dans les archives',
              style: const TextStyle(
                fontSize: 11,
                color: AppTheme.inkSecondary,
                letterSpacing: -0.1,
              ),
            ),
            const SizedBox(height: 12),

            // Search input
            Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: AppTheme.surfaceBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.borderCol, width: 1.0),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.search,
                    size: 18,
                    color: AppTheme.inkSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      onSubmitted: (_) => _loadPersons(),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.inkPrimary,
                      ),
                      decoration: const InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        fillColor: Colors.transparent,
                        hintText: 'Rechercher un nom, une histoire…',
                        hintStyle: TextStyle(
                          color: AppTheme.inkSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                  if (_hasSearchText)
                    InkWell(
                      onTap: () {
                        _searchController.clear();
                        _loadPersons();
                      },
                      child: const Icon(
                        Icons.clear,
                        size: 16,
                        color: AppTheme.inkSecondary,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // Filters by role and recorded origin
            SizedBox(
              height: 28,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _filters.length,
                separatorBuilder: (context, index) => const SizedBox(width: 6),
                itemBuilder: (ctx, idx) {
                  final filter = _filters[idx];
                  final isSelected = (_selectedFilter == filter);

                  return InkWell(
                    onTap: () {
                      setState(() => _selectedFilter = filter);
                      _loadPersons();
                    },
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      height: 28,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppTheme.crimsonAccent
                            : AppTheme.whiteBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isSelected
                              ? AppTheme.crimsonAccent
                              : AppTheme.borderCol,
                          width: 1.0,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        filter.label,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: isSelected
                              ? Colors.white
                              : AppTheme.inkSecondary,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),

            if (_isLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: CircularProgressIndicator(
                    color: AppTheme.crimsonAccent,
                  ),
                ),
              )
            else if (_persons.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.borderCol),
                ),
                child: Text(
                  _notice ?? 'Aucune notice ne correspond à cette recherche.',
                  style: const TextStyle(
                    color: AppTheme.inkSecondary,
                    fontSize: 12,
                  ),
                ),
              )
            else ...[
              ..._persons.map(
                (p) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _buildIdentityCard(
                    classification: PublicLabels.role(p.role),
                    canonicalName: p.canonicalName,
                    // Captains and owners are European actors of the voyages:
                    // an African name does not apply to their notice.
                    africanName: _isVoyageActor(p)
                        ? ''
                        : (p.africanName.isNotEmpty
                              ? 'Nom d’origine : « ${p.africanName} »'
                              : 'Autre nom non consigné dans cette notice'),
                    metadata: [
                      if (_isVoyageActor(p))
                        {
                          'label': 'Voyages documentés',
                          'val': _formatCount(p.voyageCount),
                        }
                      else
                        {
                          'label': 'Origine mentionnée',
                          'val': PublicLabels.origin(p.originEthnonym),
                        },
                      if (p.age > 0)
                        {
                          'label': p.gender.isEmpty ? 'Âge' : 'Âge · Sexe',
                          'val': p.gender.isEmpty
                              ? '${p.age} ans'
                              : '${p.age} ans • ${PublicLabels.gender(p.gender)}',
                        },
                      if (p.arrivalPlace.isNotEmpty)
                        {
                          'label': 'Navire ou lieu mentionné',
                          'val':
                              '${p.arrivalPlace} (${p.arrivalYear > 0 ? p.arrivalYear : "-"})',
                        },
                    ],
                    onTapExplore: () {
                      _showConnections(p.canonicalName, person: p);
                    },
                  ),
                ),
              ),
              ResultPager(
                page: _page,
                pageSize: _pageSize,
                total: _totalPersons,
                onPageChanged: _goToPage,
              ),
            ],

            const SizedBox(height: 8),

            // Source note
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.surfaceBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'UNE PERSONNE, UN PARCOURS, DES SOURCES.',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.crimsonAccent,
                      letterSpacing: 0.5,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Les notices reflètent les informations conservées dans les documents historiques. Les lacunes des archives demeurent visibles.',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppTheme.inkSecondary,
                      height: 1.4,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'SOURCES  ·  SlaveVoyages  /  African Names Database',
                    style: TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.inkMuted,
                      letterSpacing: 0.8,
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

  Widget _buildIdentityCard({
    required String classification,
    required String canonicalName,
    required String africanName,
    required List<Map<String, String>> metadata,
    required VoidCallback onTapExplore,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.whiteBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderCol, width: 1.0),
        boxShadow: const [
          BoxShadow(
            color: Color.fromRGBO(15, 23, 41, 0.04),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // Memorial left rule (Figma 2:425 : 1px crimson line on the left side)
          Positioned(
            left: 0,
            top: 12,
            bottom: 12,
            child: Container(
              width: 2,
              decoration: BoxDecoration(
                color: AppTheme.crimsonAccent,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Classification row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      height: 22,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: AppTheme.crimsonLight,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        classification,
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.crimsonAccent,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Canonical Name
                Text(
                  canonicalName,
                  style: const TextStyle(
                    fontFamily: 'serif',
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.inkPrimary,
                    letterSpacing: -0.3,
                  ),
                ),

                // African Origin Name
                if (africanName.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    africanName,
                    style: const TextStyle(
                      fontSize: 11,
                      fontStyle: FontStyle.italic,
                      color: AppTheme.crimsonAccent,
                    ),
                  ),
                ],
                const SizedBox(height: 10),

                // Biographical Metadata Rows
                ...metadata.map(
                  (m) => Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          m['label']!,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.inkSecondary,
                          ),
                        ),
                        Text(
                          m['val']!,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.inkPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Explore link
                InkWell(
                  onTap: onTapExplore,
                  child: const Text(
                    'Voir les sources et les liens associés  →',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.crimsonAccent,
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
}

/// A filter chip of the people directory: a role, a recorded origin, or none.
class _PersonFilter {
  final String label;
  final String role;
  final String ethnonym;

  const _PersonFilter(this.label, {this.role = '', this.ethnonym = ''});
}
