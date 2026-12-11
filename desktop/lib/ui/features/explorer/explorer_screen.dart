import 'package:flutter/material.dart';

import '../../../data/models/voyage.dart';
import '../../../data/services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../presentation/public_labels.dart';
import '../../presentation/result_pager.dart';

class ExplorerScreen extends StatefulWidget {
  final Function(String claim)? onVerifyClaim;
  final void Function(String label, {String? nodeId})? onOpenGraph;

  const ExplorerScreen({super.key, this.onVerifyClaim, this.onOpenGraph});

  @override
  State<ExplorerScreen> createState() => _ExplorerScreenState();
}

class _ExplorerScreenState extends State<ExplorerScreen> {
  final ApiService _api = ApiService();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<Voyage> _voyages = [];
  bool _isLoading = true;
  String? _notice;
  int _totalCount = 0;
  String _selectedFlag = '';
  int _currentPage = 1;
  final int _pageSize = 20;
  bool _hasSearchText = false;
  String _appliedSearch = '';

  /// Identifies the latest request so a slower, older one is ignored.
  int _requestSeq = 0;

  final List<String> _flags = [
    'Tous',
    'France',
    'Great Britain',
    'Portugal',
    'Spain',
    'Netherlands',
    'USA',
  ];

  String _countOrMissing(int value) =>
      value > 0 ? value.toString() : 'Non renseigné';

  String _disembarkedLabel(int value) => value > 0
      ? '$value personnes débarquées'
      : 'Nombre de personnes débarquées non renseigné';

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchTextChanged);
    _loadVoyages();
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

  Future<void> _loadVoyages({bool reset = false}) async {
    if (reset) _currentPage = 1;
    final request = ++_requestSeq;
    setState(() {
      _isLoading = true;
      _notice = null;
    });

    final search = _searchController.text.trim();
    try {
      final res = await _api.getVoyages(
        search: search,
        flag: _selectedFlag,
        limit: _pageSize,
        offset: (_currentPage - 1) * _pageSize,
      );
      if (!mounted || request != _requestSeq) return;
      setState(() {
        _voyages = res.voyages;
        _totalCount = res.total;
        _appliedSearch = search;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted || request != _requestSeq) return;
      setState(() {
        _voyages = [];
        _isLoading = false;
        _notice = 'Les voyages ne sont pas disponibles pour le moment.';
      });
    }
  }

  void _goToPage(int page) {
    _currentPage = page;
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
    _loadVoyages();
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
                  Text(
                    '${v.yearStart}',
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
                PublicLabels.vessel(v.vesselName),
                style: const TextStyle(
                  fontFamily: 'serif',
                  color: AppTheme.inkPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Capitaine : ${v.captainName.isNotEmpty ? v.captainName : "Non renseigné"} • Pavillon : ${PublicLabels.flag(v.nationalCarrier)}',
                style: const TextStyle(
                  color: AppTheme.inkSecondary,
                  fontSize: 12,
                ),
              ),
              const Divider(color: AppTheme.borderCol, height: 24),
              _buildDetailRow(
                'Port de départ',
                PublicLabels.place(v.embarkationPort),
              ),
              _buildDetailRow(
                'Port d’arrivée',
                PublicLabels.place(v.disembarkationPort),
              ),
              _buildDetailRow(
                'Personnes embarquées',
                _countOrMissing(v.embarkedCount),
              ),
              _buildDetailRow(
                'Personnes débarquées',
                _countOrMissing(v.disembarkedCount),
              ),
              _buildDetailRow(
                'Taux de mortalité documenté',
                v.mortalityRate > 0 ? '$mortPct%' : 'Non renseigné',
              ),
              _buildDetailRow(
                'Durée de traversée',
                v.durationDays > 0
                    ? '${v.durationDays} jours'
                    : 'Non renseignée',
              ),
              if (v.outcome.isNotEmpty)
                _buildDetailRow('Issue documentée', v.outcome),
              const SizedBox(height: 20),
              if (widget.onOpenGraph != null)
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openVoyageGraph(v);
                    },
                    icon: const Icon(
                      Icons.account_tree_outlined,
                      size: 16,
                      color: AppTheme.crimsonAccent,
                    ),
                    label: const Text(
                      'Voir le graphe et les connexions',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        color: AppTheme.crimsonAccent,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppTheme.crimsonAccent),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                ),
              if (widget.onOpenGraph != null) const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 42,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    if (widget.onVerifyClaim != null) {
                      final quantity = v.disembarkedCount > 0
                          ? '${v.disembarkedCount} personnes recensées'
                          : 'des personnes';
                      widget.onVerifyClaim!(
                        'En ${v.yearStart}, le navire ${PublicLabels.vessel(v.vesselName)} a débarqué $quantity à ${PublicLabels.place(v.disembarkationPort)} après être parti de ${PublicLabels.place(v.embarkationPort)}.',
                      );
                    }
                  },
                  icon: const Icon(
                    Icons.verified_outlined,
                    size: 16,
                    color: Colors.white,
                  ),
                  label: const Text(
                    'Vérifier cette information dans les archives',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: Colors.white,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.crimsonAccent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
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

  void _openVoyageGraph(Voyage voyage) {
    final open = widget.onOpenGraph;
    if (open == null) return;
    final vessel = PublicLabels.vessel(voyage.vesselName);
    open(vessel.isEmpty ? voyage.id : vessel, nodeId: voyage.id);
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(color: AppTheme.inkSecondary, fontSize: 12),
          ),
          Text(
            value,
            style: const TextStyle(
              color: AppTheme.inkPrimary,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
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
            // Editorial Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Traversées de l’Atlantique',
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
                      _selectedFlag.isEmpty && _appliedSearch.isEmpty
                          ? '$_totalCount voyages documentés dans SlaveVoyages'
                          : '$_totalCount voyages correspondent à cette sélection',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.inkSecondary,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(
                    Icons.refresh,
                    size: 20,
                    color: AppTheme.inkSecondary,
                  ),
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
                  const Icon(
                    Icons.search,
                    size: 18,
                    color: AppTheme.inkSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      onSubmitted: (_) => _loadVoyages(reset: true),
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
                        hintText:
                            'Rechercher un navire, un port ou un capitaine…',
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
                        _loadVoyages(reset: true);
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

            // Filtres par Pavillon
            SizedBox(
              height: 28,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _flags.length,
                separatorBuilder: (context, index) => const SizedBox(width: 6),
                itemBuilder: (ctx, idx) {
                  final flag = _flags[idx];
                  final isSelected =
                      (_selectedFlag.isEmpty && flag == 'Tous') ||
                      _selectedFlag == flag;

                  return InkWell(
                    onTap: () {
                      setState(
                        () => _selectedFlag = (flag == 'Tous' ? '' : flag),
                      );
                      _loadVoyages(reset: true);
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
                        flag == 'Tous' ? 'Tous' : PublicLabels.flag(flag),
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

            // Liste des expéditions
            if (_isLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator(
                    color: AppTheme.crimsonAccent,
                  ),
                ),
              )
            else if (_voyages.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(40),
                  child: Text(
                    _notice ?? 'Aucun voyage ne correspond à cette recherche.',
                    style: const TextStyle(color: AppTheme.inkMuted),
                  ),
                ),
              )
            else ...[
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _voyages.length,
                itemBuilder: (ctx, idx) {
                  final v = _voyages[idx];
                  final mort = v.mortalityRate > 0
                      ? '${(v.mortalityRate * 100).toStringAsFixed(1)}%'
                      : 'Non renseigné';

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
                                  PublicLabels.vessel(v.vesselName),
                                  style: const TextStyle(
                                    fontFamily: 'serif',
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                    color: AppTheme.inkPrimary,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.surfaceBg,
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(
                                      color: AppTheme.borderCol,
                                    ),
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
                                const Icon(
                                  Icons.arrow_forward,
                                  size: 12,
                                  color: AppTheme.crimsonAccent,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    '${PublicLabels.place(v.embarkationPort)} → ${PublicLabels.place(v.disembarkationPort)}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppTheme.inkSecondary,
                                    ),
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
                                  'Pavillon : ${PublicLabels.flag(v.nationalCarrier)}',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: AppTheme.inkMuted,
                                  ),
                                ),
                                Row(
                                  children: [
                                    Text(
                                      _disembarkedLabel(v.disembarkedCount),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: AppTheme.inkPrimary,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Décès recensés : $mort',
                                      style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 10,
                                        color: v.mortalityRate > 0.15
                                            ? AppTheme.crimsonAccent
                                            : AppTheme.inkMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            if (widget.onOpenGraph != null) ...[
                              const SizedBox(height: 8),
                              InkWell(
                                onTap: () => _openVoyageGraph(v),
                                child: const Text(
                                  'Voir le graphe et les connexions  →',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.crimsonAccent,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
              ResultPager(
                page: _currentPage,
                pageSize: _pageSize,
                total: _totalCount,
                onPageChanged: _goToPage,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
