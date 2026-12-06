import 'package:flutter/material.dart';

import '../../../data/services/api_service.dart';
import '../../presentation/app_language.dart';
import '../../theme/app_theme.dart';

class _CypherExample {
  final String en;
  final String fr;
  final String cypher;

  const _CypherExample(this.en, this.fr, this.cypher);

  String get label => tr(en, fr);
}

/// Read-only Cypher console over the embedded Relate store. Statements run in
/// process through the Go engine; the store is opened read-only and write
/// clauses are refused before they reach it.
class CypherConsole extends StatefulWidget {
  const CypherConsole({super.key});

  @override
  State<CypherConsole> createState() => _CypherConsoleState();
}

class _CypherConsoleState extends State<CypherConsole> {
  static const int _maxRows = 50;

  static const List<_CypherExample> _examples = [
    _CypherExample(
      'What the graph holds',
      'Contenu du graphe',
      'MATCH (n)\n'
          'RETURN labels(n)[0] AS label, count(*) AS nodes\n'
          'ORDER BY nodes DESC',
    ),
    _CypherExample(
      'Shortest path',
      'Plus court chemin',
      "MATCH p = SHORTEST 1 (a:Captain {name: 'Dosset, Pierre'})\n"
          '  -[:COMMANDED|OWNED_VOYAGE|OPERATED_VOYAGE]-+\n'
          "  (b:Owner {name: 'Royal African Company'})\n"
          'RETURN length(p) AS hops,\n'
          '  [n IN nodes(p) | coalesce(n.name, toString(n.voyageId))] AS path',
    ),
    _CypherExample(
      'Named people per voyage',
      'Personnes nommées par voyage',
      'MATCH (p:Person)-[:TRAVELED_ON]->(v:Voyage)<-[:OPERATED_VOYAGE]-(s:Vessel)\n'
          'RETURN s.name AS vessel, v.voyageId AS voyage, v.YEARAM AS year,\n'
          '  count(p) AS namedPeople\n'
          'ORDER BY namedPeople DESC LIMIT 10',
    ),
    _CypherExample(
      'Full-text search',
      'Recherche plein texte',
      'MATCH (v:Vessel)\n'
          "SEARCH v IN (FULLTEXT INDEX vessel_fts FOR 'Aurore' LIMIT 5) SCORE AS score\n"
          'RETURN v.name AS vessel, v.flag AS flag, score',
    ),
    _CypherExample(
      'Ports within 100 km',
      'Ports à moins de 100 km',
      "MATCH (w:Place {name: 'Whydah'})\n"
          'MATCH (p:Place)\n'
          'WHERE p <> w AND point.distance(p.location, w.location) < 100000\n'
          'RETURN p.name AS port,\n'
          '  round(point.distance(p.location, w.location) / 1000) AS km\n'
          'ORDER BY km',
    ),
    _CypherExample(
      'Captains by region, 1780s',
      'Capitaines par région, années 1780',
      'MATCH (c:Captain)-[:COMMANDED]->(v:Voyage)-[:DISEMBARKED_AT]->(:Place)\n'
          '  -[:IN_REGION]->(r:Region)\n'
          'WHERE v.YEARAM >= 1780 AND v.YEARAM <= 1790\n'
          'RETURN r.name AS region, count(DISTINCT v) AS voyages,\n'
          '  count(DISTINCT c) AS captains\n'
          'ORDER BY voyages DESC LIMIT 10',
    ),
  ];

  final ApiService _api = ApiService();
  late final TextEditingController _controller = TextEditingController(
    text: _examples.first.cypher,
  );

  bool _running = false;
  String? _error;
  List<String> _columns = const [];
  List<Map<String, dynamic>> _rows = const [];
  int _elapsedMs = 0;
  bool _hasResult = false;

  @override
  void initState() {
    super.initState();
    // Open on a result rather than on an empty table.
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final statement = _controller.text.trim();
    if (statement.isEmpty || _running) return;
    setState(() {
      _running = true;
      _error = null;
    });
    try {
      final res = await _api.executeCypher(statement);
      if (!mounted) return;
      setState(() {
        _columns =
            (res['columns'] as List<dynamic>?)
                ?.map((c) => c.toString())
                .toList() ??
            const [];
        _rows =
            (res['rows'] as List<dynamic>?)
                ?.map((r) => Map<String, dynamic>.from(r as Map))
                .toList() ??
            const [];
        _elapsedMs = (res['execution_ms'] as num?)?.toInt() ?? 0;
        _hasResult = true;
        _running = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error
            .toString()
            .replaceFirst('Exception: ', '')
            .replaceFirst('Relate FFI error: ', '');
        _hasResult = false;
        _running = false;
      });
    }
  }

  String _cell(Object? value) {
    if (value == null) return '—';
    if (value is double && value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    if (value is Map && value['name'] != null) return value['name'].toString();
    if (value is List) return value.map(_cell).join(' → ');
    return value.toString();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr(
            'Query the embedded Relate graph directly. The store is opened read-only: statements that write are refused.',
            'Interrogez directement le graphe Relate embarqué. Le magasin est ouvert en lecture seule : les instructions d’écriture sont refusées.',
          ),
          style: const TextStyle(
            fontSize: 11.5,
            color: AppTheme.inkSecondary,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final example in _examples)
              ActionChip(
                visualDensity: VisualDensity.compact,
                backgroundColor: AppTheme.surfaceBg,
                side: const BorderSide(color: AppTheme.borderCol),
                label: Text(
                  example.label,
                  style: const TextStyle(fontSize: 10.5),
                ),
                onPressed: () {
                  _controller.text = example.cypher;
                  _run();
                },
              ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _controller,
          minLines: 4,
          maxLines: 10,
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 12,
            height: 1.45,
            color: AppTheme.inkPrimary,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: AppTheme.surfaceBg,
            hintText: 'MATCH (n) RETURN count(n)',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppTheme.borderCol),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            ElevatedButton.icon(
              onPressed: _running ? null : _run,
              icon: _running
                  ? const SizedBox(
                      width: 13,
                      height: 13,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.play_arrow, size: 16),
              label: Text(
                tr('Run on Relate', 'Exécuter sur Relate'),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.crimsonAccent,
                foregroundColor: Colors.white,
              ),
            ),
            const SizedBox(width: 12),
            if (_hasResult)
              Expanded(
                child: Text(
                  _rows.length > _maxRows
                      ? tr(
                          '${_rows.length} rows · first $_maxRows shown · $_elapsedMs ms',
                          '${_rows.length} lignes · $_maxRows premières affichées · $_elapsedMs ms',
                        )
                      : tr(
                          '${_rows.length} ${_rows.length == 1 ? 'row' : 'rows'} · $_elapsedMs ms',
                          '${_rows.length} ${_rows.length == 1 ? 'ligne' : 'lignes'} · $_elapsedMs ms',
                        ),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.inkSecondary,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (_error != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.warningBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: SelectableText(
              _error!,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppTheme.warningText,
                height: 1.4,
              ),
            ),
          )
        else if (_hasResult && _rows.isEmpty)
          Text(
            tr('The statement returned no row.', 'Aucune ligne renvoyée.'),
            style: const TextStyle(fontSize: 12, color: AppTheme.inkSecondary),
          )
        else if (_hasResult)
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.borderCol),
            ),
            clipBehavior: Clip.antiAlias,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 34,
                dataRowMinHeight: 30,
                dataRowMaxHeight: 44,
                columnSpacing: 28,
                dividerThickness: 0,
                border: const TableBorder(
                  horizontalInside: BorderSide(color: AppTheme.borderCol),
                ),
                headingRowColor: WidgetStateProperty.all(AppTheme.surfaceBg),
                columns: [
                  for (final column in _columns)
                    DataColumn(
                      label: Text(
                        column,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.inkPrimary,
                        ),
                      ),
                    ),
                ],
                rows: [
                  for (final row in _rows.take(_maxRows))
                    DataRow(
                      cells: [
                        for (final column in _columns)
                          DataCell(
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 620),
                              child: SelectableText(
                                _cell(row[column]),
                                maxLines: 2,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppTheme.inkPrimary,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
