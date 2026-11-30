import 'package:flutter/material.dart';
import '../../../data/models/voyage.dart';
import '../../../data/services/api_service.dart';
import '../../theme/app_theme.dart';

class ExplorerScreen extends StatefulWidget {
  final Function(String claim)? onVerifyClaim;

  const ExplorerScreen({super.key, this.onVerifyClaim});

  @override
  State<ExplorerScreen> createState() => _ExplorerScreenState();
}

class _ExplorerScreenState extends State<ExplorerScreen> {
  final ApiService _api = ApiService();
  final TextEditingController _searchController = TextEditingController();

  List<Voyage> _voyages = [];
  bool _isLoading = true;
  int _totalCount = 0;
  String _selectedFlag = '';
  int _currentPage = 1;
  final int _pageSize = 20;

  final List<String> _flags = [
    'Tous',
    'France',
    'Great Britain',
    'Portugal',
    'Spain',
    'Netherlands',
    'USA'
  ];

  @override
  void initState() {
    super.initState();
    _loadVoyages();
  }

  Future<void> _loadVoyages({bool reset = false}) async {
    if (reset) _currentPage = 1;
    setState(() => _isLoading = true);

    try {
      final flagFilter = _selectedFlag == 'Tous' ? '' : _selectedFlag;
      final res = await _api.getVoyages(
        search: _searchController.text.trim(),
        flag: flagFilter,
        limit: _pageSize,
        offset: (_currentPage - 1) * _pageSize,
      );

      setState(() {
        _voyages = res.voyages;
        _totalCount = res.total;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur chargement: $e'), backgroundColor: AppTheme.roseAccent),
        );
      }
    }
  }

  void _showVoyageDetails(Voyage v) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final mortPct = (v.mortalityRate * 100).toStringAsFixed(1);
        return Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.cyanAccent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: AppTheme.cyanAccent.withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      'ID: ${v.id}',
                      style: const TextStyle(color: AppTheme.cyanAccent, fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                  Text(
                    'Année ${v.yearStart}',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                v.vesselName.isNotEmpty ? v.vesselName : 'Navire non nommé',
                style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                'Capitaine : ${v.captainName.isNotEmpty ? v.captainName : "Inconnu"} • Pavillon : ${v.nationalCarrier}',
                style: const TextStyle(color: Colors.white60, fontSize: 13),
              ),
              const Divider(color: AppTheme.borderCol, height: 24),
              _buildDetailRow('Port d\'embarquement', v.embarkationPort.isNotEmpty ? v.embarkationPort : '-'),
              _buildDetailRow('Port de débarquement', v.disembarkationPort.isNotEmpty ? v.disembarkationPort : '-'),
              _buildDetailRow('Captifs embarqués', '${v.embarkedCount} personnes'),
              _buildDetailRow('Captifs débarqués', '${v.disembarkedCount} personnes'),
              _buildDetailRow('Taux de mortalité', '$mortPct%'),
              _buildDetailRow('Durée de traversée', '${v.durationDays} jours'),
              _buildDetailRow('Issue / Statut', v.outcome),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    if (widget.onVerifyClaim != null) {
                      widget.onVerifyClaim!(
                        'En ${v.yearStart}, le navire négrier ${v.vesselName} a débarqué ${v.disembarkedCount} captifs à ${v.disembarkationPort} après être parti de ${v.embarkationPort}',
                      );
                    }
                  },
                  icon: const Icon(Icons.verified_outlined, size: 18),
                  label: const Text('Auditer cette expédition avec GraphRAG'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.amberAccent,
                    foregroundColor: AppTheme.darkBg,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.white54, fontSize: 13)),
          Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Base SlaveVoyages', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            Text(
              '$_totalCount expéditions répertoriées (RelateDB)',
              style: const TextStyle(fontSize: 11, color: Colors.white54),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, size: 20),
            onPressed: () => _loadVoyages(reset: true),
          ),
        ],
      ),
      body: Column(
        children: [
          // Barre de recherche mobile
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              onSubmitted: (_) => _loadVoyages(reset: true),
              decoration: InputDecoration(
                hintText: 'Rechercher un navire, port, capitaine...',
                prefixIcon: const Icon(Icons.search, size: 20, color: Colors.white54),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.clear, size: 18, color: Colors.white54),
                  onPressed: () {
                    _searchController.clear();
                    _loadVoyages(reset: true);
                  },
                ),
              ),
            ),
          ),

          // Filtres par Pavillon (Chips horizontales défilables)
          SizedBox(
            height: 38,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: _flags.length,
              separatorBuilder: (context, index) => const SizedBox(width: 8),
              itemBuilder: (ctx, idx) {
                final flag = _flags[idx];
                final isSelected = (_selectedFlag.isEmpty && flag == 'Tous') || _selectedFlag == flag;
                return ChoiceChip(
                  label: Text(flag, style: TextStyle(fontSize: 11, color: isSelected ? AppTheme.darkBg : Colors.white70)),
                  selected: isSelected,
                  selectedColor: AppTheme.amberAccent,
                  backgroundColor: AppTheme.cardBg,
                  side: BorderSide(color: isSelected ? AppTheme.amberAccent : AppTheme.borderCol),
                  onSelected: (val) {
                    setState(() => _selectedFlag = (flag == 'Tous' ? '' : flag));
                    _loadVoyages(reset: true);
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 8),

          // Liste des expéditions
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppTheme.amberAccent))
                : _voyages.isEmpty
                    ? const Center(
                        child: Text('Aucune expédition trouvée', style: TextStyle(color: Colors.white54)),
                      )
                    : RefreshIndicator(
                        onRefresh: () => _loadVoyages(reset: true),
                        color: AppTheme.amberAccent,
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 80),
                          itemCount: _voyages.length,
                          itemBuilder: (ctx, idx) {
                            final v = _voyages[idx];
                            final mort = (v.mortalityRate * 100).toStringAsFixed(1);
                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: InkWell(
                                onTap: () => _showVoyageDetails(v),
                                borderRadius: BorderRadius.circular(14),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            v.vesselName.isNotEmpty ? v.vesselName : 'Navire inconnu',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 15,
                                              color: Colors.white,
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: Colors.white10,
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              '${v.yearStart}',
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                                color: AppTheme.amberAccent,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Row(
                                        children: [
                                          const Icon(Icons.arrow_forward, size: 13, color: AppTheme.cyanAccent),
                                          const SizedBox(width: 4),
                                          Expanded(
                                            child: Text(
                                              '${v.embarkationPort.isNotEmpty ? v.embarkationPort : "?"} ➔ ${v.disembarkationPort.isNotEmpty ? v.disembarkationPort : "?"}',
                                              style: const TextStyle(fontSize: 12, color: Colors.white70),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            'Pavillon : ${v.nationalCarrier}',
                                            style: const TextStyle(fontSize: 11, color: Colors.white54),
                                          ),
                                          Row(
                                            children: [
                                              Text(
                                                '${v.disembarkedCount} débarqués',
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                  color: AppTheme.emeraldAccent,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                '($mort% mort.)',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  color: v.mortalityRate > 0.15 ? AppTheme.roseAccent : Colors.white38,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}
