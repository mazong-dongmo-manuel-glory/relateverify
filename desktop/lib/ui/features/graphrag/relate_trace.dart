import 'package:flutter/material.dart';

import '../../presentation/app_language.dart';
import '../../theme/app_theme.dart';

/// Collapsed by default under an answer: which graph tool ran, the paths it
/// walked and the Cypher statement Relate executed.
class RelateTrace extends StatelessWidget {
  final String tool;
  final List<String> cypher;
  final List<String> paths;
  final int elapsedMs;

  const RelateTrace({
    super.key,
    this.tool = '',
    this.cypher = const [],
    this.paths = const [],
    this.elapsedMs = 0,
  });

  @override
  Widget build(BuildContext context) {
    final statements = cypher.where((q) => q.trim().isNotEmpty).toList();
    final walked = paths.where((p) => p.trim().isNotEmpty).toList();
    if (statements.isEmpty && walked.isEmpty && tool.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    final title = tr('How Relate answered', 'Comment Relate a répondu');
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        dense: true,
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 4),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        expandedAlignment: Alignment.centerLeft,
        iconColor: AppTheme.crimsonAccent,
        collapsedIconColor: AppTheme.inkSecondary,
        leading: const Icon(
          Icons.schema_outlined,
          size: 16,
          color: AppTheme.crimsonAccent,
        ),
        title: Text(
          elapsedMs > 0 ? '$title · $elapsedMs ms' : title,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppTheme.inkSecondary,
          ),
        ),
        children: [
          if (tool.trim().isNotEmpty)
            _line(tr('Graph tool', 'Outil de graphe'), tool.trim()),
          for (final path in walked.take(4)) _line(tr('Path', 'Chemin'), path),
          for (final statement in statements.take(2)) _code(statement.trim()),
        ],
      ),
    );
  }

  Widget _line(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: SelectableText.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label${tr(':', ' :')} ',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          TextSpan(text: value),
        ],
      ),
      style: const TextStyle(
        fontSize: 10.5,
        color: AppTheme.inkSecondary,
        height: 1.4,
      ),
    ),
  );

  Widget _code(String statement) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 2, bottom: 4),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: AppTheme.surfaceBg,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: AppTheme.borderCol),
    ),
    child: SelectableText(
      statement,
      style: const TextStyle(
        fontFamily: 'monospace',
        fontSize: 10.5,
        height: 1.45,
        color: AppTheme.inkPrimary,
      ),
    ),
  );
}
