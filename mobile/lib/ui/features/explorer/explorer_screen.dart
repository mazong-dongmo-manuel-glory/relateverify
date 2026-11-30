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
    }
  }

  void _showVoyageDetails(Voyage v) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.whiteBg,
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
                    color: AppTheme.borderCol,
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
                      color: AppTheme.surfaceBg,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: AppTheme.borderCol),
                    ),
                    child: Text(
                      'ID: ${v.id}',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        color: AppTheme.inkSecondary,
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  Text(
                    'Année ${v.yearStart}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      color: AppTheme.crimsonAccent,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                v.vesselName.isNotEmpty ? v.vesselName : 'Navire non nommé',
                style: const TextStyle(
                  fontFamily: 'serif',
                  color: AppTheme.inkPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Capitaine : ${v.captainName.isNotEmpty ? v.captainName : "Inconnu"} • Pavillon : ${v.nationalCarrier}',
                style: const TextStyle(color: AppTheme.inkSecondary, fontSize: 12),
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
                height: 42,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    if (widget.onVerifyClaim != null) {
                      widget.onVerifyClaim!(
                        'En ${v.yearStart}, le navire négrier ${v.vesselName} a débarqué ${v.disembarkedCount} captifs à ${v.disembarkationPort} après être parti de ${v.embarkationPort}',
                      );
                    }
                  },
                  icon: const Icon(Icons.verified_outlined, size: 16, color: Colors.white),
                  label: const Text(
                    'Auditer cette expédition avec GraphRAG',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.white),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.crimsonAccent,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    elevation: 0,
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
          Text(label, style: const TextStyle(color: AppTheme.inkSecondary, fontSize: 12)),
          Text(value, style: const TextStyle(color: AppTheme.inkPrimary, fontWeight: FontWeight.w600, fontSize: 12)),
        ],
      ),
    );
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
            // Editorial Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Base SlaveVoyages',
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
                      '$_totalCount expéditions répertoriées (RelateDB)',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.inkSecondary,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.refresh, size: 20, color: AppTheme.inkSecondary),
                  onPressed: () => _loadVoyages(reset: true),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Barre de recherche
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
                  const Icon(Icons.search, size: 18, color: AppTheme.inkSecondary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      onSubmitted: (_) => _loadVoyages(reset: true),
                      style: const TextStyle(fontSize: 12, color: AppTheme.inkPrimary),
                      decoration: const InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        fillColor: Colors.transparent,
                        hintText: 'Rechercher un navire, port, capitaine…',
                        hintStyle: TextStyle(color: AppTheme.inkSecondary, fontSize: 12),
                      ),
                    ),
                  ),
                  if (_searchController.text.isNotEmpty)
                    InkWell(
                      onTap: () {
                        _searchController.clear();
                        _loadVoyages(reset: true);
                      },
                      child: const Icon(Icons.clear, size: 16, color: AppTheme.inkSecondary),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // Filtres par Pavillon
            SizedBox(
              height: 28,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _flags.length,
                separatorBuilder: (context, index) => const SizedBox(width: 6),
                itemBuilder: (ctx, idx) {
                  final flag = _flags[idx];
                  final isSelected = (_selectedFlag.isEmpty && flag == 'Tous') || _selectedFlag == flag;

                  return InkWell(
                    onTap: () {
                      setState(() => _selectedFlag = (flag == 'Tous' ? '' : flag));
                      _loadVoyages(reset: true);
                    },
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      height: 28,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: isSelected ? AppTheme.crimsonAccent : AppTheme.whiteBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isSelected ? AppTheme.crimsonAccent : AppTheme.borderCol,
                          width: 1.0,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        flag,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: isSelected ? Colors.white : AppTheme.inkSecondary,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),

            // Liste des expéditions
            if (_isLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator(color: AppTheme.crimsonAccent),
                ),
              )
            else if (_voyages.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(40),
                  child: Text('Aucune expédition trouvée', style: TextStyle(color: AppTheme.inkMuted)),
                ),
              )
            else
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _voyages.length,
                itemBuilder: (ctx, idx) {
                  final v = _voyages[idx];
                  final mort = (v.mortalityRate * 100).toStringAsFixed(1);

                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: AppTheme.whiteBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.borderCol, width: 1.0),
                    ),
                    child: InkWell(
                      onTap: () => _showVoyageDetails(v),
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  v.vesselName.isNotEmpty ? v.vesselName : 'Navire inconnu',
                                  style: const TextStyle(
                                    fontFamily: 'serif',
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                    color: AppTheme.inkPrimary,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppTheme.surfaceBg,
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: AppTheme.borderCol),
                                  ),
                                  child: Text(
                                    '${v.yearStart}',
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.crimsonAccent,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                const Icon(Icons.arrow_forward, size: 12, color: AppTheme.crimsonAccent),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    '${v.embarkationPort.isNotEmpty ? v.embarkationPort : "?"} → ${v.disembarkationPort.isNotEmpty ? v.disembarkationPort : "?"}',
                                    style: const TextStyle(fontSize: 11, color: AppTheme.inkSecondary),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Pavillon : ${v.nationalCarrier}',
                                  style: const TextStyle(fontSize: 10, color: AppTheme.inkMuted),
                                ),
                                Row(
                                  children: [
                                    Text(
                                      '${v.disembarkedCount} débarqués',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: AppTheme.inkPrimary,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      '($mort% mort.)',
                                      style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 10,
                                        color: v.mortalityRate > 0.15 ? AppTheme.crimsonAccent : AppTheme.inkMuted,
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
          ],
        ),
      ),
    );
  }
}
