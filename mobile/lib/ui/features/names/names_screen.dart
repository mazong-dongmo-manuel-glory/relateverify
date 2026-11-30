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

  @override
  void initState() {
    super.initState();
    _loadPersons();
  }

  Future<void> _loadPersons() async {
    setState(() => _isLoading = true);
    try {
      final res = await _api.getPersons(
        search: _searchController.text.trim(),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Noms Africains & Biographies', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        actions: [
          IconButton(icon: const Icon(Icons.refresh, size: 20), onPressed: _loadPersons),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchController,
              onSubmitted: (_) => _loadPersons(),
              decoration: InputDecoration(
                hintText: 'Chercher un individu, ethnonyme, rôle...',
                prefixIcon: const Icon(Icons.search, size: 20, color: Colors.white54),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.clear, size: 18, color: Colors.white54),
                  onPressed: () {
                    _searchController.clear();
                    _loadPersons();
                  },
                ),
              ),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppTheme.amberAccent))
                : _persons.isEmpty
                    ? const Center(child: Text('Aucun profil trouvé', style: TextStyle(color: Colors.white54)))
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 80),
                        itemCount: _persons.length,
                        itemBuilder: (ctx, idx) {
                          final p = _persons[idx];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: AppTheme.amberAccent.withValues(alpha: 0.15),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: AppTheme.amberAccent.withValues(alpha: 0.3)),
                                        ),
                                        child: Text(
                                          p.role.isNotEmpty ? p.role : 'Captif Documenté',
                                          style: const TextStyle(
                                            color: AppTheme.amberAccent,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 10,
                                          ),
                                        ),
                                      ),
                                      Text(p.id, style: const TextStyle(color: Colors.white38, fontSize: 10, fontFamily: 'monospace')),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    p.canonicalName,
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                                  ),
                                  if (p.africanName.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      'Nom d\'origine : « ${p.africanName} »',
                                      style: TextStyle(color: AppTheme.amberAccent.withValues(alpha: 0.9), fontSize: 12, fontStyle: FontStyle.italic),
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Text(
                                        'Ethnonyme : ${p.originEthnonym.isNotEmpty ? p.originEthnonym : "Non spécifié"}',
                                        style: const TextStyle(color: Colors.white70, fontSize: 12),
                                      ),
                                      if (p.age > 0) ...[
                                        const Text(' • ', style: TextStyle(color: Colors.white38)),
                                        Text('${p.age} ans (${p.gender})', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                                      ],
                                    ],
                                  ),
                                  if (p.arrivalPlace.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      'Arrivée : ${p.arrivalPlace} (${p.arrivalYear > 0 ? p.arrivalYear : "-"})',
                                      style: const TextStyle(color: Colors.white54, fontSize: 11),
                                    ),
                                  ],
                                  const Divider(color: AppTheme.borderCol, height: 20),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text('Source : Enslaved.org', style: TextStyle(color: Colors.white38, fontSize: 10)),
                                      TextButton.icon(
                                        onPressed: () {
                                          if (widget.onAskGraphRAG != null) {
                                            widget.onAskGraphRAG!(p.canonicalName);
                                          }
                                        },
                                        icon: const Icon(Icons.auto_awesome, size: 14, color: AppTheme.cyanAccent),
                                        label: const Text('Raisonner avec IA', style: TextStyle(color: AppTheme.cyanAccent, fontSize: 11, fontWeight: FontWeight.bold)),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
