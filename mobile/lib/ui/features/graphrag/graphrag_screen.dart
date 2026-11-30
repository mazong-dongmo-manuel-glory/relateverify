import 'package:flutter/material.dart';
import '../../../data/models/graphrag.dart';
import '../../../data/services/api_service.dart';
import '../../theme/app_theme.dart';

class GraphRAGScreen extends StatefulWidget {
  final String? initialQuery;

  const GraphRAGScreen({super.key, this.initialQuery});

  @override
  State<GraphRAGScreen> createState() => _GraphRAGScreenState();
}

class _GraphRAGScreenState extends State<GraphRAGScreen> {
  final ApiService _api = ApiService();
  final TextEditingController _queryController = TextEditingController();

  bool _isProcessing = false;
  VerdictResponse? _verdict;
  GraphRAGResponse? _graphragResp;

  final List<Map<String, String>> _presets = [
    {
      'label': 'Cas 1 • Vérifié',
      'sub': 'L\'Aurore (1784)',
      'claim': 'En 1784, le navire négrier L\'Aurore a débarqué 308 captifs à Cap-Français après être parti de Ouidah',
      'type': 'verified',
    },
    {
      'label': 'Cas 2 • Contredit',
      'sub': 'La Concorde (1792)',
      'claim': 'En 1792, le navire La Concorde a débarqué 450 captifs à la Barbade',
      'type': 'contradicted',
    },
    {
      'label': 'Cas 3 • Biais Colonial',
      'sub': 'Cuba/Brésil (1820-1830)',
      'claim': 'Entre 1820 et 1830, les registres coloniaux sous-estiment les débarquements illégaux de captifs à Cuba et au Brésil',
      'type': 'bias',
    },
    {
      'label': 'Cas 4 • Bio GraphRAG',
      'sub': 'Olaudah Equiano',
      'claim': 'Qui était Olaudah Equiano et quel navire a-t-il côtoyé ?',
      'type': 'bio',
    },
  ];

  @override
  void initState() {
    super.initState();
    if (widget.initialQuery != null && widget.initialQuery!.isNotEmpty) {
      _queryController.text = widget.initialQuery!;
      _submit();
    } else {
      _queryController.text = _presets[0]['claim']!;
    }
  }

  Future<void> _submit() async {
    final text = _queryController.text.trim();
    if (text.isEmpty) return;

    setState(() {
      _isProcessing = true;
      _verdict = null;
      _graphragResp = null;
    });

    try {
      if (text.toLowerCase().startsWith('qui ') || text.toLowerCase().contains('quel navire') || text.toLowerCase().contains('biographie')) {
        final resp = await _api.executeGraphRAG(text);
        setState(() {
          _graphragResp = resp;
          _isProcessing = false;
        });
      } else {
        final resp = await _api.verifyClaimSync(text);
        setState(() {
          _verdict = resp;
          _isProcessing = false;
        });
      }
    } catch (e) {
      setState(() => _isProcessing = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur audit : $e'), backgroundColor: AppTheme.roseAccent),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('GraphRAG & Audit IA', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Input Bar
            Container(
              decoration: BoxDecoration(
                color: AppTheme.cardBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.borderCol),
              ),
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  TextField(
                    controller: _queryController,
                    maxLines: 3,
                    style: const TextStyle(fontSize: 13, color: Colors.white),
                    decoration: const InputDecoration(
                      hintText: 'Saisissez une assertion ou question historique...',
                      fillColor: AppTheme.darkBg,
                      border: InputBorder.none,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _isProcessing ? null : _submit,
                      icon: _isProcessing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.darkBg),
                            )
                          : const Icon(Icons.bolt, size: 18),
                      label: Text(_isProcessing ? 'Audit en cours...' : 'Auditer l\'Assertion'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.amberAccent,
                        foregroundColor: AppTheme.darkBg,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Presets démo
            const Text(
              'Cas de Démonstration (1 Clic) :',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white54, letterSpacing: 0.5),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 58,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _presets.length,
                separatorBuilder: (context, index) => const SizedBox(width: 8),
                itemBuilder: (ctx, idx) {
                  final p = _presets[idx];
                  return InkWell(
                    onTap: () {
                      _queryController.text = p['claim']!;
                      _submit();
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      width: 160,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppTheme.borderCol),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            p['label']!,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: p['type'] == 'verified'
                                  ? AppTheme.emeraldAccent
                                  : p['type'] == 'contradicted'
                                      ? AppTheme.roseAccent
                                      : p['type'] == 'bias'
                                          ? AppTheme.amberAccent
                                          : AppTheme.cyanAccent,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            p['sub']!,
                            style: const TextStyle(fontSize: 10, color: Colors.white54),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 20),

            // Résultats : Verdict d'Audit
            if (_verdict != null) ...[
              _buildVerdictCard(_verdict!),
              const SizedBox(height: 16),
              _buildDiffTable(_verdict!.diffTable),
              const SizedBox(height: 16),
              _buildCitationsCard(_verdict!.citations),
            ],

            // Résultats : GraphRAG Biographique / Sémantique
            if (_graphragResp != null) ...[
              _buildGraphRAGCard(_graphragResp!),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildVerdictCard(VerdictResponse v) {
    Color badgeColor;
    String badgeText;
    switch (v.verdict) {
      case 'VERIFIED':
        badgeColor = AppTheme.emeraldAccent;
        badgeText = 'VERIFIED • VÉRIFIÉ PAR LES ARCHIVES';
        break;
      case 'CONTRADICTED':
        badgeColor = AppTheme.roseAccent;
        badgeText = 'CONTRADICTED • CONTREDIT PAR LES ARCHIVES';
        break;
      case 'PARTIALLY_VERIFIED':
        badgeColor = AppTheme.amberAccent;
        badgeText = 'PARTIALLY_VERIFIED • PARTIELLEMENT VÉRIFIÉ';
        break;
      default:
        badgeColor = Colors.white54;
        badgeText = 'UNVERIFIED • NON DOCUMENTÉ DANS RELATEDB';
    }

    return Container(
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: badgeColor.withValues(alpha: 0.35)),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: badgeColor.withValues(alpha: 0.4)),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(color: badgeColor, fontWeight: FontWeight.bold, fontSize: 10),
                ),
              ),
              Text(
                '${v.executionMs} ms',
                style: const TextStyle(fontSize: 10, color: Colors.white38, fontFamily: 'monospace'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(v.summary, style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.4)),
          if (v.archivalCaveat.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.darkBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.amberAccent.withValues(alpha: 0.25)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.warning_amber_rounded, size: 16, color: AppTheme.amberAccent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      v.archivalCaveat,
                      style: const TextStyle(color: Colors.white70, fontSize: 11, height: 1.3),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDiffTable(List<DiffEntry> diffs) {
    if (diffs.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Tableau de Confrontation (Diff RelateDB) :',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white70),
        ),
        const SizedBox(height: 8),
        ...diffs.map((d) {
          final isMatch = d.status == 'MATCH';
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(d.dimension, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.white)),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: isMatch ? AppTheme.emeraldAccent.withValues(alpha: 0.15) : AppTheme.roseAccent.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          isMatch ? 'CONFORME' : 'CONTRADICTION',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            color: isMatch ? AppTheme.emeraldAccent : AppTheme.roseAccent,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text('Affirmé : ${d.claimedValue}', style: const TextStyle(fontSize: 11, color: Colors.white54)),
                      ),
                      Expanded(
                        child: Text('Archive : ${d.archivalValue}', style: const TextStyle(fontSize: 11, color: AppTheme.amberAccent, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('[RelateDB: ${d.citationId}]', style: const TextStyle(color: AppTheme.cyanAccent, fontSize: 10, fontFamily: 'monospace')),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildCitationsCard(List<String> citations) {
    if (citations.isEmpty) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Preuves Archivistiques Liées :', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white70)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              children: citations.map((c) {
                return Chip(
                  backgroundColor: AppTheme.darkBg,
                  label: Text(c, style: const TextStyle(color: AppTheme.cyanAccent, fontSize: 10, fontFamily: 'monospace')),
                  padding: EdgeInsets.zero,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGraphRAGCard(GraphRAGResponse r) {
    return Card(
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
                    color: AppTheme.cyanAccent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text('RÉPONSE GRAPHRAG', style: TextStyle(color: AppTheme.cyanAccent, fontWeight: FontWeight.bold, fontSize: 10)),
                ),
                Text('${r.executionMs} ms', style: const TextStyle(color: Colors.white38, fontSize: 10, fontFamily: 'monospace')),
              ],
            ),
            const SizedBox(height: 12),
            Text(r.answer, style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.4)),
            if (r.reasoningPaths.isNotEmpty) ...[
              const Divider(color: AppTheme.borderCol, height: 24),
              const Text('Chemin de Raisonnement dans le Graphe :', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.white70)),
              const SizedBox(height: 8),
              ...r.reasoningPaths.map((p) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      const Icon(Icons.hub_outlined, size: 14, color: AppTheme.amberAccent),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(p.explanation, style: const TextStyle(fontSize: 11, color: Colors.white70)),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }
}
