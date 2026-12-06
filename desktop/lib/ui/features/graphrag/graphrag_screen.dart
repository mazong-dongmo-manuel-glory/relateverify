import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/ai/relate_agent_service.dart';
import '../../../data/models/graphrag.dart';
import '../../../data/services/api_service.dart';
import '../../presentation/app_language.dart';
import '../../presentation/public_labels.dart';
import '../../theme/app_theme.dart';
import 'cypher_console.dart';
import 'relate_trace.dart';

class GraphRAGScreen extends StatefulWidget {
  final String? initialQuery;
  final ValueChanged<String>? onOpenEntity;

  const GraphRAGScreen({super.key, this.initialQuery, this.onOpenEntity});

  @override
  State<GraphRAGScreen> createState() => _GraphRAGScreenState();
}

class _GraphRAGScreenState extends State<GraphRAGScreen> {
  final ApiService _api = ApiService();
  final RelateAgentService _agent = RelateAgentService.instance;

  final TextEditingController _agentController = TextEditingController();
  final TextEditingController _auditController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();

  // 0 = questions, 1 = fact check, 2 = archive search, 3 = Cypher console
  int _activeTab = 0;

  // Agent chat turns
  final List<AgentTurnUpdate> _agentHistory = [];
  bool _agentRunning = false;

  // Audit Diff state
  bool _isAuditing = false;
  VerdictResponse? _verdict;
  int _selectedPresetIndex = 0;

  // Fulltext search state
  bool _isSearching = false;
  SemanticSearchResponse? _searchResponse;
  String _selectedEntityFilter = 'ALL';
  String? _searchNotice;

  late final List<String> _agentQuickQuestions = [
    tr('Who was Olaudah Equiano?', 'Qui était Olaudah Equiano ?'),
    tr(
      'How many people were disembarked from the Clotilda in 1860?',
      'Combien de personnes ont été débarquées du Clotilda en 1860 ?',
    ),
    tr(
      'What is the connection between Dosset, Pierre and Royal African Company?',
      'Quel est le lien entre Dosset, Pierre et Royal African Company ?',
    ),
    tr(
      'Which ports are near Ouidah?',
      'Quels sont les ports proches de Ouidah ?',
    ),
    tr('Which ship carried Bora?', 'Quel navire a transporté Bora ?'),
    tr(
      'How many voyages reached Jamaica between 1780 and 1790?',
      'Combien de voyages sont arrivés en Jamaïque entre 1780 et 1790 ?',
    ),
  ];

  // One preset per outcome of a check: corroborated, partly corroborated,
  // contradicted, and not documented at all.
  late final List<Map<String, String>> _presets = [
    {
      'label': 'Clotilda, 1860',
      'claim': tr(
        'In 1860, Captain William Foster sailed the Clotilda from Ouidah to Mobile, with 110 people disembarked.',
        'En 1860, le capitaine William Foster a commandé le Clotilda de Ouidah à Mobile, avec 110 personnes débarquées.',
      ),
    },
    {
      'label': 'L’Aurore, 1784',
      'claim': tr(
        "In 1784, the ship L'Aurore embarked 350 people at Ouidah under Captain De La Vergnier and disembarked 308 at Cap-Français.",
        "En 1784, le navire L'Aurore a embarqué 350 personnes à Ouidah sous le commandement du capitaine De La Vergnier et en a débarqué 308 au Cap-Français.",
      ),
    },
    {
      'label': 'La Concorde, 1792',
      'claim': tr(
        'In 1792, the French ship La Concorde disembarked 450 people at Barbados.',
        'En 1792, le navire français La Concorde a débarqué 450 personnes à la Barbade.',
      ),
    },
    {
      'label': tr('Invented ship', 'Navire inventé'),
      'claim': tr(
        'In 1811, the brig Étoile-du-Matin disembarked 320 captives at Charleston under Captain Jean Morel.',
        'En 1811, le brick Étoile-du-Matin a débarqué 320 captifs à Charleston sous le commandement du capitaine Jean Morel.',
      ),
    },
  ];

  late final List<Map<String, String>> _entityFilters = [
    {'id': 'ALL', 'label': tr('All', 'Tous')},
    {'id': 'Voyage', 'label': 'Voyages'},
    {'id': 'Vessel', 'label': tr('Vessels', 'Navires')},
    {'id': 'Person', 'label': tr('People', 'Personnes')},
    {'id': 'Place', 'label': tr('Places', 'Lieux')},
    {'id': 'ArchiveSource', 'label': 'Archives'},
  ];

  @override
  void initState() {
    super.initState();
    unawaited(_agent.ensureInitialized());

    _auditController.text = _presets[0]['claim']!;
    _searchController.text = 'Clotilda';

    if (widget.initialQuery != null && widget.initialQuery!.isNotEmpty) {
      _agentController.text = widget.initialQuery!;
      _askAgent(widget.initialQuery!);
    } else {
      _agentController.text = _agentQuickQuestions[0];
    }
  }

  @override
  void didUpdateWidget(covariant GraphRAGScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialQuery != null &&
        widget.initialQuery!.isNotEmpty &&
        widget.initialQuery != oldWidget.initialQuery) {
      setState(() => _activeTab = 0);
      _agentController.text = widget.initialQuery!;
      _askAgent(widget.initialQuery!);
    }
  }

  @override
  void dispose() {
    _agentController.dispose();
    _auditController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _askAgent([String? customQuestion]) async {
    final q = (customQuestion ?? _agentController.text).trim();
    if (q.isEmpty || _agentRunning) return;
    if (customQuestion != null) {
      _agentController.text = q;
    }

    setState(() => _agentRunning = true);
    int? turnIndex;

    try {
      await for (final update in _agent.askAgentStream(q)) {
        if (!mounted) return;
        setState(() {
          if (turnIndex == null) {
            _agentHistory.insert(0, update);
            turnIndex = 0;
          } else {
            _agentHistory[turnIndex!] = update;
          }
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'The answer could not be prepared. Try again in a moment.',
                'La réponse n’a pas pu être préparée. Réessayez dans un instant.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _agentRunning = false);
    }
  }

  Future<void> _submitAudit() async {
    final claim = _auditController.text.trim();
    if (claim.isEmpty || _isAuditing) return;
    setState(() {
      _isAuditing = true;
      _verdict = null;
    });
    try {
      final v = await _api.verifyClaimSync(claim);
      if (!mounted) return;
      setState(() {
        _verdict = v;
        _isAuditing = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _isAuditing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Checking against the archives is unavailable at the moment.',
                'La vérification des archives est indisponible pour le moment.',
              ),
            ),
          ),
        );
      }
    }
  }

  Future<void> _runSearch([String? qOverride]) async {
    final q = (qOverride ?? _searchController.text).trim();
    if (q.isEmpty) return;
    setState(() => _isSearching = true);
    try {
      final res = await _api.semanticSearch(
        q,
        entityType: _selectedEntityFilter,
        limit: 20,
      );
      if (!mounted) return;
      setState(() {
        _searchResponse = res;
        _searchNotice = null;
        _isSearching = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isSearching = false;
          _searchNotice = tr(
            'Searching the archives is temporarily unavailable.',
            'La recherche dans les archives est momentanément indisponible.',
          );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.whiteBg,
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('History assistant', 'Assistant historique'),
                  style: const TextStyle(
                    fontFamily: 'serif',
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.inkPrimary,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 6),
                const SizedBox(height: 12),

                // 3-Tab Switcher
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.borderCol),
                  ),
                  child: Row(
                    children: [
                      _tabBtn(0, 'Questions'),
                      _tabBtn(1, tr('Fact check', 'Vérification')),
                      _tabBtn(2, 'Archives'),
                      _tabBtn(3, 'Cypher'),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                if (_activeTab == 0) _buildAgentSection(),
                if (_activeTab == 1) _buildAuditSection(),
                if (_activeTab == 2) _buildSearchSection(),
                if (_activeTab == 3) const CypherConsole(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tabBtn(int idx, String title) {
    final active = _activeTab == idx;
    return Expanded(
      child: InkWell(
        onTap: () {
          setState(() => _activeTab = idx);
          if (idx == 2 && _searchResponse == null) _runSearch();
        },
        borderRadius: BorderRadius.circular(8),
        child: Container(
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? AppTheme.crimsonAccent : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: active ? Colors.white : AppTheme.inkSecondary,
            ),
          ),
        ),
      ),
    );
  }

  /// Tells the reader when answers are not (yet) written by the local model,
  /// with the download or loading progress and a way to retry after a failure.
  Widget _buildModelStatus() {
    return ValueListenableBuilder<AgentModelState>(
      valueListenable: _agent.modelState,
      builder: (context, state, _) {
        if (state != AgentModelState.loading &&
            state != AgentModelState.unavailable) {
          return const SizedBox.shrink();
        }
        final loading = state == AgentModelState.loading;
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: AppTheme.surfaceBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppTheme.borderCol),
          ),
          child: Row(
            children: [
              if (loading)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppTheme.crimsonAccent,
                  ),
                )
              else
                const Icon(
                  Icons.info_outline,
                  size: 16,
                  color: AppTheme.inkSecondary,
                ),
              const SizedBox(width: 10),
              Expanded(
                child: loading
                    ? ValueListenableBuilder<String>(
                        valueListenable: _agent.statusLabel,
                        builder: (context, status, _) => Text(
                          tr(
                            '$status — meanwhile, answers are factual '
                                'summaries drawn from the archives.',
                            '$status — en attendant, les réponses sont des '
                                'synthèses factuelles tirées des archives.',
                          ),
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.inkSecondary,
                            height: 1.35,
                          ),
                        ),
                      )
                    : Text(
                        tr(
                          'The local writing assistant is not available. '
                              'Answers are factual summaries drawn from '
                              'the archives.',
                          'L’assistant de rédaction local n’est pas disponible. '
                              'Les réponses sont des synthèses factuelles tirées '
                              'des archives.',
                        ),
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.inkSecondary,
                          height: 1.35,
                        ),
                      ),
              ),
              if (!loading)
                TextButton(
                  onPressed: () =>
                      unawaited(_agent.ensureInitialized(retry: true)),
                  child: Text(
                    tr('Retry', 'Réessayer'),
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAgentSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildModelStatus(),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppTheme.surfaceBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.borderCol),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(
                  'What would you like to know?',
                  'Que souhaitez-vous savoir ?',
                ),
                style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.inkMuted,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _agentController,
                maxLines: 2,
                minLines: 1,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppTheme.inkPrimary,
                ),
                decoration: InputDecoration(
                  hintText: tr(
                    'E.g. Who was Olaudah Equiano? How many people travelled on the Clotilda?',
                    'Ex. : Qui était Olaudah Equiano ? Combien de personnes ont voyagé sur le Clotilda ?',
                  ),
                  hintStyle: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.inkMuted,
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: AppTheme.borderCol),
                  ),
                ),
                onSubmitted: (_) => _askAgent(),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 38,
                child: ElevatedButton.icon(
                  onPressed: _agentRunning ? null : () => _askAgent(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.crimsonAccent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  icon: _agentRunning
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.search, size: 16),
                  label: Text(
                    _agentRunning
                        ? tr(
                            'Searching the archives…',
                            'Recherche dans les archives…',
                          )
                        : tr('Find an answer', 'Rechercher une réponse'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _agentQuickQuestions.map((q) {
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ActionChip(
                  label: Text(
                    q,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: AppTheme.inkPrimary,
                    ),
                  ),
                  backgroundColor: AppTheme.surfaceBg,
                  side: const BorderSide(color: AppTheme.borderCol),
                  onPressed: _agentRunning ? null : () => _askAgent(q),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 12),

        if (_agentHistory.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.surfaceBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.borderCol),
            ),
            child: Text(
              tr(
                'Answers rely on the records and crossings preserved in the archives. '
                    'Sources may be incomplete or contradictory; each result should be read in its historical context.',
                'Les réponses s’appuient sur les notices et les traversées conservées dans les archives. '
                    'Les sources peuvent être incomplètes ou contradictoires ; chaque résultat doit être lu avec son contexte historique.',
              ),
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.inkSecondary,
                height: 1.45,
              ),
            ),
          )
        else
          ..._agentHistory.map(_buildAgentTurnCard),
      ],
    );
  }

  Widget _buildAgentTurnCard(AgentTurnUpdate turn) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderCol),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(
              'Your question: ${turn.question}',
              'Votre question : ${turn.question}',
            ),
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.inkPrimary,
            ),
          ),
          const SizedBox(height: 6),
          const SizedBox(height: 10),
          Text(
            turn.answerText,
            style: const TextStyle(
              fontSize: 13,
              color: AppTheme.inkPrimary,
              height: 1.48,
            ),
          ),
          if (turn.evidenceGraph != null &&
              turn.evidenceGraph!.nodes.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              tr(
                'Connected items in the archives',
                'Éléments reliés dans les archives',
              ),
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppTheme.inkSecondary,
              ),
            ),
            const SizedBox(height: 5),
            Wrap(
              spacing: 5,
              runSpacing: 2,
              children: turn.evidenceGraph!.nodes
                  .where((node) => node.name.trim().isNotEmpty)
                  .take(12)
                  .map(
                    (node) => ActionChip(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: AppTheme.surfaceBg,
                      side: const BorderSide(color: AppTheme.borderCol),
                      avatar: Icon(
                        Icons.account_tree_outlined,
                        size: 14,
                        color: AppTheme.crimsonAccent,
                      ),
                      label: Text(
                        '${node.name} · ${PublicLabels.entityType(node.label)}',
                        style: const TextStyle(fontSize: 10.5),
                      ),
                      onPressed: widget.onOpenEntity == null
                          ? null
                          : () => widget.onOpenEntity!(node.name),
                    ),
                  )
                  .toList(),
            ),
            if (turn.evidenceGraph!.edges.isNotEmpty) ...[
              const SizedBox(height: 5),
              ...turn.evidenceGraph!.edges.take(4).map((edge) {
                final names = {
                  for (final node in turn.evidenceGraph!.nodes)
                    node.id: node.name,
                };
                final from = names[edge.source] ?? edge.source;
                final to = names[edge.target] ?? edge.target;
                return Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    '$from ${PublicLabels.relation(edge.label)} $to',
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: AppTheme.inkSecondary,
                    ),
                  ),
                );
              }),
            ],
          ],
          if (turn.citations.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: turn.citations.take(4).map((c) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.verifiedBg,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: AppTheme.verifiedBorder),
                  ),
                  child: Text(
                    tr('Archive reference: $c', 'Référence d’archive : $c'),
                    style: const TextStyle(
                      fontSize: 9.5,
                      color: AppTheme.verifiedGreen,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
          if (!turn.isStreaming)
            RelateTrace(
              tool: turn.toolUsed,
              cypher: [turn.cypher],
              paths: turn.graphPaths,
              elapsedMs: turn.graphMs,
            ),
        ],
      ),
    );
  }

  Widget _buildAuditSection() {
    final v = _verdict;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: List.generate(_presets.length, (i) {
              final sel = _selectedPresetIndex == i;
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(
                    _presets[i]['label']!,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: sel ? Colors.white : AppTheme.inkPrimary,
                    ),
                  ),
                  selected: sel,
                  selectedColor: AppTheme.crimsonAccent,
                  backgroundColor: AppTheme.surfaceBg,
                  side: BorderSide(
                    color: sel ? AppTheme.crimsonAccent : AppTheme.borderCol,
                  ),
                  onSelected: (_) {
                    setState(() {
                      _selectedPresetIndex = i;
                      _auditController.text = _presets[i]['claim']!;
                    });
                    _submitAudit();
                  },
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _auditController,
          maxLines: 3,
          style: const TextStyle(fontSize: 12.5, color: AppTheme.inkPrimary),
          decoration: InputDecoration(
            filled: true,
            fillColor: AppTheme.surfaceBg,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppTheme.borderCol),
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          height: 38,
          child: ElevatedButton(
            onPressed: _isAuditing ? null : _submitAudit,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.crimsonAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              _isAuditing
                  ? tr('Consulting the archives…', 'Consultation des archives…')
                  : tr(
                      'Check against the archives',
                      'Vérifier dans les archives',
                    ),
            ),
          ),
        ),
        if (v != null) ...[
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _isPositiveVerdict(v.verdict)
                  ? AppTheme.verifiedBg
                  : const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _isPositiveVerdict(v.verdict)
                    ? AppTheme.verifiedBorder
                    : const Color(0xFFFECACA),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _verdictLabel(v.verdict),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: _isPositiveVerdict(v.verdict)
                        ? AppTheme.verifiedGreen
                        : AppTheme.crimsonAccent,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  v.summary,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.inkPrimary,
                    height: 1.4,
                  ),
                ),
                if (v.archivalCaveat.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    v.archivalCaveat,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.inkSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          RelateTrace(
            cypher: v.cypherQueries,
            paths: v.graphPaths,
            elapsedMs: v.executionMs,
          ),
          if (v.diffTable.isNotEmpty) ...[
            const SizedBox(height: 10),
            ...v.diffTable.map(
              (d) => Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppTheme.borderCol),
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(
                        d.dimension,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        tr(
                          'Statement: ${d.claimedValue}',
                          'Information proposée : ${d.claimedValue}',
                        ),
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.inkSecondary,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 4,
                      child: Text(
                        tr(
                          'Archives: ${d.archivalValue}',
                          'Archives : ${d.archivalValue}',
                        ),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      _diffStatus(d.status),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: d.status == 'MATCH'
                            ? AppTheme.verifiedGreen
                            : AppTheme.crimsonAccent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }

  bool _isPositiveVerdict(String verdict) =>
      verdict == 'VERIFIED' || verdict == 'PARTIALLY_VERIFIED';

  String _verdictLabel(String verdict) {
    switch (verdict) {
      case 'VERIFIED':
        return tr(
          'Statement corroborated by the archives',
          'Information corroborée par les archives',
        );
      case 'PARTIALLY_VERIFIED':
        return tr(
          'Statement partly corroborated',
          'Information partiellement corroborée',
        );
      case 'CONTRADICTED':
        return tr(
          'Statement contradicted by the sources',
          'Information en contradiction avec les sources',
        );
      default:
        return tr(
          'Statement cannot be verified with the sources consulted',
          'Information non vérifiable avec les sources consultées',
        );
    }
  }

  String _diffStatus(String status) {
    switch (status) {
      case 'MATCH':
        return tr('Matches', 'Concorde');
      case 'MISMATCH':
        return tr('Differs', 'Diffère');
      case 'IMPUTED':
        return tr('Estimate', 'Estimation');
      case 'MISSING':
        return tr('Not documented', 'Non documenté');
      default:
        return tr('To review', 'À examiner');
    }
  }

  Widget _buildSearchSection() {
    final res = _searchResponse;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchController,
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText: tr(
                    'Search for a name, a vessel, a port or an archive…',
                    'Rechercher un nom, un navire, un port ou une archive…',
                  ),
                  filled: true,
                  fillColor: AppTheme.surfaceBg,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: AppTheme.borderCol),
                  ),
                ),
                onSubmitted: (_) => _runSearch(),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: _isSearching ? null : () => _runSearch(),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.crimsonAccent,
                foregroundColor: Colors.white,
              ),
              child: Text(tr('Search', 'Chercher')),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _entityFilters.map((f) {
              final sel = _selectedEntityFilter == f['id'];
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(
                    f['label']!,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: sel ? Colors.white : AppTheme.inkPrimary,
                    ),
                  ),
                  selected: sel,
                  selectedColor: AppTheme.crimsonAccent,
                  backgroundColor: AppTheme.surfaceBg,
                  side: BorderSide(
                    color: sel ? AppTheme.crimsonAccent : AppTheme.borderCol,
                  ),
                  onSelected: (_) {
                    setState(() => _selectedEntityFilter = f['id']!);
                    _runSearch();
                  },
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 10),
        if (_isSearching)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(),
            ),
          )
        else if (_searchNotice != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              _searchNotice!,
              style: const TextStyle(color: AppTheme.inkSecondary),
            ),
          )
        else if (res != null)
          ...res.results.isEmpty
              ? [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      tr(
                        'No record matches this search.',
                        'Aucune notice ne correspond à cette recherche.',
                      ),
                      style: const TextStyle(color: AppTheme.inkSecondary),
                    ),
                  ),
                ]
              : res.results.map(
                  (m) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.borderCol),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              PublicLabels.entityType(m.entityType),
                              style: const TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.crimsonAccent,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          m.title,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.inkPrimary,
                          ),
                        ),
                        if (m.subtitle.isNotEmpty)
                          Text(
                            m.subtitle,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppTheme.inkSecondary,
                            ),
                          ),
                        if (m.snippet.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            m.snippet,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppTheme.inkMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
      ],
    );
  }
}
