import 'package:flutter/material.dart';
import '../../../data/models/person.dart';
import '../../../data/services/api_service.dart';
import '../../theme/app_theme.dart';

class NamesScreen extends StatefulWidget {
  final Function(String name)? onAskGraphRAG;

  const NamesScreen({super.key, this.onAskGraphRAG});

  @override
  State<NamesScreen> createState() => _NamesScreenState();
}

class _NamesScreenState extends State<NamesScreen> {
  final ApiService _api = ApiService();
  final TextEditingController _searchController = TextEditingController();

  List<Person> _persons = [];
  bool _isLoading = true;

  String _selectedEthnonym = 'Tous';
  final List<String> _ethnonyms = [
    'Tous',
    'Yoruba',
    'Igbo',
    'Ashanti',
    'Kongo',
    'Hausa',
  ];

  @override
  void initState() {
    super.initState();
    _loadPersons();
  }

  Future<void> _loadPersons() async {
    setState(() => _isLoading = true);
    try {
      final query = _searchController.text.trim();
      final res = await _api.getPersons(
        search: query,
        limit: 50,
      );
      setState(() {
        _persons = res.persons;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  List<Person> get _filteredPersons {
    if (_selectedEthnonym == 'Tous') return _persons;
    return _persons.where((p) {
      return p.originEthnonym.toLowerCase().contains(_selectedEthnonym.toLowerCase());
    }).toList();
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
            // 1. Editorial Header (Figma 2:103)
            const Text(
              'Noms Africains & Biographies',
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
              'Mémorial des Individus Enslaved.org',
              style: TextStyle(
                fontSize: 11,
                color: AppTheme.inkSecondary,
                letterSpacing: -0.1,
              ),
            ),
            const SizedBox(height: 12),

            // 2. Search and Ethnonym Filters (Figma 2:405)
            // Search Input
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
                      style: const TextStyle(fontSize: 12, color: AppTheme.inkPrimary),
                      decoration: const InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        fillColor: Colors.transparent,
                        hintText: 'Rechercher un nom, une histoire…',
                        hintStyle: TextStyle(color: AppTheme.inkSecondary, fontSize: 12),
                      ),
                    ),
                  ),
                  if (_searchController.text.isNotEmpty)
                    InkWell(
                      onTap: () {
                        _searchController.clear();
                        _loadPersons();
                      },
                      child: const Icon(Icons.clear, size: 16, color: AppTheme.inkSecondary),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // Ethnonym filters row (Figma 2:411)
            SizedBox(
              height: 28,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _ethnonyms.length,
                separatorBuilder: (context, index) => const SizedBox(width: 6),
                itemBuilder: (ctx, idx) {
                  final eth = _ethnonyms[idx];
                  final isSelected = (_selectedEthnonym == eth);

                  return InkWell(
                    onTap: () {
                      setState(() => _selectedEthnonym = eth);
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
                        eth,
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

            // 3. Featured Identity Record 1: Olaudah Equiano (Figma 2:424)
            _buildIdentityCard(
              classification: 'Abolitionniste & Écrivain',
              id: 'p_equiano',
              canonicalName: 'Olaudah Equiano',
              africanName: 'Nom africain d’origine : « Gustavus Vassa / Olauda »',
              metadata: const [
                {'label': 'Ethnonyme', 'val': 'Igbo (Biafra)'},
                {'label': 'Naissance estimée', 'val': '1745'},
                {'label': 'Affranchissement', 'val': '1766'},
              ],
              onTapExplore: () {
                if (widget.onAskGraphRAG != null) {
                  widget.onAskGraphRAG!('Olaudah Equiano');
                }
              },
            ),
            const SizedBox(height: 12),

            // 4. Featured Identity Record 2: Amina (Figma 2:443)
            _buildIdentityCard(
              classification: 'Captive Documentée',
              id: 'p_name_amina',
              canonicalName: 'Amina',
              africanName: 'Nom d’origine : « Aminata » (Kano)',
              metadata: const [
                {'label': 'Ethnonyme', 'val': 'Hausa'},
                {'label': 'Âge · Sexe', 'val': '19 ans • Femme'},
                {'label': 'Documentée sur', 'val': 'L’Aurore (1784)'},
              ],
              onTapExplore: () {
                if (widget.onAskGraphRAG != null) {
                  widget.onAskGraphRAG!('Amina');
                }
              },
            ),
            const SizedBox(height: 12),

            // Additional loaded persons if any
            if (_isLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: CircularProgressIndicator(color: AppTheme.crimsonAccent),
                ),
              )
            else
              ..._filteredPersons
                  .where((p) => p.canonicalName != 'Olaudah Equiano' && p.canonicalName != 'Amina')
                  .map((p) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _buildIdentityCard(
                          classification: p.role.isNotEmpty ? p.role : 'Captif Documenté',
                          id: p.id,
                          canonicalName: p.canonicalName,
                          africanName: p.africanName.isNotEmpty
                              ? 'Nom d’origine : « ${p.africanName} »'
                              : 'Nom africain d’origine non enregistré',
                          metadata: [
                            {'label': 'Ethnonyme', 'val': p.originEthnonym.isNotEmpty ? p.originEthnonym : 'Non spécifié'},
                            if (p.age > 0) {'label': 'Âge · Sexe', 'val': '${p.age} ans • ${p.gender}'},
                            if (p.arrivalPlace.isNotEmpty)
                              {'label': 'Documenté sur', 'val': '${p.arrivalPlace} (${p.arrivalYear > 0 ? p.arrivalYear : "-"})'},
                          ],
                          onTapExplore: () {
                            if (widget.onAskGraphRAG != null) {
                              widget.onAskGraphRAG!(p.canonicalName);
                            }
                          },
                        ),
                      )),

            const SizedBox(height: 8),

            // 5. Memory and source plurality (Figma 2:462)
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
                    'DERRIÈRE CHAQUE NOM, UNE VIE.',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.crimsonAccent,
                      letterSpacing: 0.5,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Croiser les registres avec les récits de vie, sans réduire une personne à une ligne d’archive.',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppTheme.inkSecondary,
                      height: 1.4,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'SOURCES  ·  Enslaved.org  /  SlaveVoyages',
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
    required String id,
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
                    Text(
                      id,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9,
                        color: AppTheme.inkMuted,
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
                const SizedBox(height: 4),

                // African Origin Name
                Text(
                  africanName,
                  style: const TextStyle(
                    fontSize: 11,
                    fontStyle: FontStyle.italic,
                    color: AppTheme.crimsonAccent,
                  ),
                ),
                const SizedBox(height: 10),

                // Biographical Metadata Rows
                ...metadata.map((m) => Padding(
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
                    )),
                const SizedBox(height: 10),

                // Explore link
                InkWell(
                  onTap: onTapExplore,
                  child: const Text(
                    'Explorer le graphe biographique  →',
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
