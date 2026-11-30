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

  int _selectedPresetIndex = 0;

  final List<Map<String, dynamic>> _presets = [
    {
      'label': '✓ Cas 1 : L’Aurore 1784 (Vérifié)',
      'claim': 'En 1784, le navire négrier L’Aurore a débarqué 308 captifs à Cap-Français après être parti de Ouidah',
      'verdict': 'VERIFIED • CONFORME AUX ARCHIVES SLAVEVOYAGES',
      'isVerified': true,
      'explanation': 'L’assertion est rigoureusement confirmée par les registres de SlaveVoyages (ID: 30001). Le navire L’Aurore a débarqué 308 captifs.',
      'biasCaution': 'Les registres d’amirauté sous-évaluent systématiquement les pertes humaines avant l’embarquement.',
      'table': [
        {'dim': 'Port de départ', 'affirme': 'Ouidah', 'preuve': 'Ouidah', 'status': '✓'},
        {'dim': 'Débarquement', 'affirme': 'Cap-Français', 'preuve': 'Cap-Français', 'status': '✓'},
        {'dim': 'Date', 'affirme': '1784', 'preuve': '1784', 'status': '✓'},
        {'dim': 'Captifs', 'affirme': '308', 'preuve': '308', 'status': '✓'},
      ],
      'archiveId': 'arc_sv_aurore_1784',
    },
    {
      'label': '✗ Cas 2 : La Concorde 1792 (Contredit)',
      'claim': 'En 1792, le navire La Concorde a débarqué 450 captifs à la Barbade',
      'verdict': 'CONTRADICTED • ARCHIVE DISCORDANTE',
      'isVerified': false,
      'explanation': 'Contredit par les registres d’amirauté. La Concorde a débarqué ses captifs à Saint-Domingue et non à la Barbade.',
      'biasCaution': 'Attention aux confusions toponymiques coloniales entre possessions britanniques et françaises.',
      'table': [
        {'dim': 'Port de départ', 'affirme': 'Juda', 'preuve': 'Juda (Bénin)', 'status': '✓'},
        {'dim': 'Débarquement', 'affirme': 'Barbade', 'preuve': 'Cap-Français', 'status': '✗'},
        {'dim': 'Date', 'affirme': '1792', 'preuve': '1792', 'status': '✓'},
        {'dim': 'Captifs', 'affirme': '450', 'preuve': '312', 'status': '✗'},
      ],
      'archiveId': 'arc_sv_concorde_1792',
    },
    {
      'label': '⚠ Cas 3 : Biais colonial Cuba 1820',
      'claim': 'Entre 1820 et 1830, les registres espagnols reflètent fidèlement tous les captifs débarqués à Cuba',
      'verdict': 'HISTORIOGRAPHICAL CAUTION • BIAIS MAJEUR',
      'isVerified': false,
      'explanation': 'La traite illégale post-1820 sous pavillon espagnol a donné lieu à une sous-déclaration systématique de plus de 40% des arrivées.',
      'biasCaution': 'Les amirautés coloniales détruisaient les journaux de bord pour masquer le trafic clandestin.',
      'table': [
        {'dim': 'Période', 'affirme': '1820-1830', 'preuve': '1820-1830', 'status': '✓'},
        {'dim': 'Fiabilité registres', 'affirme': 'Fidèle', 'preuve': 'Biais > 40%', 'status': '⚠'},
        {'dim': 'Région', 'affirme': 'Cuba', 'preuve': 'Cuba (Illégal)', 'status': '⚠'},
      ],
      'archiveId': 'arc_sv_cuba_1820',
    },
  ];

  @override
  void initState() {
    super.initState();
    if (widget.initialQuery != null && widget.initialQuery!.isNotEmpty) {
      _queryController.text = widget.initialQuery!;
      _submit();
    } else {
      _queryController.text = _presets[0]['claim'] as String;
    }
  }

  Future<void> _submit() async {
    final text = _queryController.text.trim();
    if (text.isEmpty) return;

    setState(() {
      _isProcessing = true;
      _verdict = null;
    });

    try {
      if (text.toLowerCase().startsWith('qui ') ||
          text.toLowerCase().contains('quel navire') ||
          text.toLowerCase().contains('biographie')) {
        final resp = await _api.executeGraphRAG(text);
        setState(() {
          _verdict = VerdictResponse(
            claim: text,
            verdict: 'VERIFIED • ANALYSE BIOGRAPHIQUE GRAPHRAG',
            summary: resp.answer,
            archivalCaveat: 'Perspective historiographique : ${resp.perspective.isNotEmpty ? resp.perspective : "Multi-sources croisées"}',
            diffTable: [],
            citations: resp.citations,
            executionMs: resp.executionMs,
          );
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
    }
  }

  void _selectPreset(int index) {
    setState(() {
      _selectedPresetIndex = index;
      _queryController.text = _presets[index]['claim'] as String;
      _verdict = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final curPreset = _presets[_selectedPresetIndex];

    return Scaffold(
      backgroundColor: AppTheme.whiteBg,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Editorial Header (Figma 2:58)
            const Text(
              'GraphRAG & Audit d’Assertions',
              style: TextStyle(
                fontFamily: 'serif',
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: AppTheme.inkPrimary,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 6),
            // Sovereign engine offline status pill (Figma 2:753)
            Container(
              height: 22,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: AppTheme.surfaceBg,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 5,
                    height: 5,
                    decoration: const BoxDecoration(
                      color: Color(0xFF16A34A), // Green dot
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    'Go Embarqué FFI • Hors-Ligne',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.normal,
                      color: AppTheme.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 2. Assertion to investigate card (Figma 2:331)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.whiteBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderCol, width: 1.0),
              ),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.search,
                          size: 16,
                          color: AppTheme.inkSecondary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _queryController,
                          maxLines: 2,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.inkPrimary,
                            height: 1.4,
                          ),
                          decoration: const InputDecoration(
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            fillColor: Colors.transparent,
                            hintText: 'Saisissez une assertion historique…',
                            hintStyle: TextStyle(color: AppTheme.inkMuted, fontSize: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Button: Auditer avec GraphRAG (Figma 2:337)
                  SizedBox(
                    width: double.infinity,
                    height: 33,
                    child: ElevatedButton.icon(
                      onPressed: _isProcessing ? null : _submit,
                      icon: _isProcessing
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.bolt, size: 15, color: Colors.white),
                      label: Text(
                        _isProcessing ? 'Audit en cours…' : 'Auditer avec GraphRAG',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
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
                ],
              ),
            ),
            const SizedBox(height: 10),

            // 3. Benchmark cases chips (Figma 2:341)
            SizedBox(
              height: 28,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _presets.length,
                separatorBuilder: (context, index) => const SizedBox(width: 6),
                itemBuilder: (ctx, idx) {
                  final p = _presets[idx];
                  final isSelected = (_selectedPresetIndex == idx);
                  final isCas1 = (idx == 0);

                  final bgCol = isSelected
                      ? (isCas1 ? AppTheme.verifiedBg : AppTheme.surfaceBg)
                      : AppTheme.whiteBg;
                  final borderCol = isSelected
                      ? (isCas1 ? AppTheme.verifiedBorder : AppTheme.borderCol)
                      : AppTheme.borderCol;
                  final textCol = isSelected
                      ? (isCas1 ? AppTheme.verifiedGreen : AppTheme.inkPrimary)
                      : AppTheme.inkSecondary;

                  return InkWell(
                    onTap: () => _selectPreset(idx),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      height: 28,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: bgCol,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: borderCol, width: 1.0),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        p['label'] as String,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: textCol,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),

            // 4. Multi-agent verification pipeline (Figma 2:348)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Column(
                children: [
                  // Heading row
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'PIPELINE MULTI-AGENT',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.inkSecondary,
                          letterSpacing: 0.5,
                        ),
                      ),
                      Text(
                        'Google ADK Go · 52 ms',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9,
                          color: AppTheme.inkMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  _buildAgentStep('Agent 1 • Extraction Sémantique', '18 ms'),
                  const SizedBox(height: 5),
                  _buildAgentStep('Agent 2 • Traversée RelateDB Cypher 25', '12 ms'),
                  const SizedBox(height: 5),
                  _buildAgentStep('Agent 3 • Audit Strict Température 0.0', '22 ms'),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 5. Archival verdict & historiographical caution (Figma 2:367)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.whiteBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderCol, width: 1.0),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Verified verdict badge
                  Container(
                    height: 24,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: AppTheme.verifiedBg,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.verified,
                          size: 14,
                          color: AppTheme.verifiedGreen,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _verdict?.verdict ?? curPreset['verdict'] as String,
                          style: const TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.verifiedGreen,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Explanation
                  Text(
                    _verdict?.summary ?? curPreset['explanation'] as String,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.inkPrimary,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Colonial documentary bias caution box (Figma 2:373)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppTheme.warningBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.crimsonAccent, width: 1.0),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '⚠  BIAIS DOCUMENTAIRE COLONIAL',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.crimsonAccent,
                            letterSpacing: 0.4,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _verdict?.archivalCaveat ?? curPreset['biasCaution'] as String,
                          style: const TextStyle(
                            fontSize: 10,
                            color: AppTheme.crimsonAccent,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 6. Archival confrontation · Diff table (Figma 2:376)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'CONFRONTATION DES ARCHIVES',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.inkSecondary,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  decoration: BoxDecoration(
                    color: AppTheme.whiteBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.borderCol, width: 1.0),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      // Table header
                      Container(
                        height: 24,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        color: AppTheme.whiteBg,
                        child: const Row(
                          children: [
                            Expanded(flex: 3, child: Text('Dimension', style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: AppTheme.inkSecondary))),
                            Expanded(flex: 3, child: Text('Affirmé', style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: AppTheme.inkSecondary))),
                            Expanded(flex: 4, child: Text('Preuve RelateDB', style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: AppTheme.inkSecondary))),
                            SizedBox(width: 30, child: Text('Statut', textAlign: TextAlign.center, style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: AppTheme.inkSecondary))),
                          ],
                        ),
                      ),
                      // Rows
                      ...List.generate((curPreset['table'] as List).length, (i) {
                        final row = (curPreset['table'] as List)[i] as Map<String, dynamic>;
                        final isEven = (i % 2 == 0);
                        final status = row['status'] as String;

                        return Container(
                          height: 21,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          color: isEven ? AppTheme.surfaceBg : AppTheme.whiteBg,
                          child: Row(
                            children: [
                              Expanded(flex: 3, child: Text(row['dim'] as String, style: const TextStyle(fontSize: 9, color: AppTheme.inkSecondary))),
                              Expanded(flex: 3, child: Text(row['affirme'] as String, style: const TextStyle(fontSize: 9, color: AppTheme.inkSecondary))),
                              Expanded(flex: 4, child: Text(row['preuve'] as String, style: const TextStyle(fontSize: 9, color: AppTheme.inkSecondary))),
                              SizedBox(
                                width: 30,
                                child: Text(
                                  status,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: status == '✓' ? AppTheme.verifiedGreen : AppTheme.crimsonAccent,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '[RelateDB: ${curPreset['archiveId']}]',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    color: AppTheme.inkMuted,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAgentStep(String title, String latency) {
    return Container(
      height: 23,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: AppTheme.surfaceBg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.check,
            size: 13,
            color: AppTheme.verifiedGreen,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 10,
                color: AppTheme.inkPrimary,
              ),
            ),
          ),
          Text(
            latency,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 9,
              color: AppTheme.inkSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
