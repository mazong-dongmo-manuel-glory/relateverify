import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_language.dart';

/// Previous / next controls for a paged result list. Hidden when everything
/// fits on one page.
class ResultPager extends StatelessWidget {
  /// 1-based page currently shown.
  final int page;
  final int pageSize;
  final int total;
  final ValueChanged<int> onPageChanged;

  const ResultPager({
    super.key,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.onPageChanged,
  });

  int get pageCount => total <= 0 ? 1 : ((total - 1) ~/ pageSize) + 1;

  @override
  Widget build(BuildContext context) {
    final pages = pageCount;
    if (pages <= 1) return const SizedBox.shrink();
    final first = (page - 1) * pageSize + 1;
    final last = (page * pageSize).clamp(first, total);
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          TextButton.icon(
            onPressed: page > 1 ? () => onPageChanged(page - 1) : null,
            icon: const Icon(Icons.chevron_left, size: 16),
            label: Text(
              tr('Previous', 'Précédent'),
              style: const TextStyle(fontSize: 11),
            ),
          ),
          Flexible(
            child: Text(
              tr(
                '$first–$last of $total  ·  page $page / $pages',
                '$first–$last sur $total  ·  page $page / $pages',
              ),
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                color: AppTheme.inkSecondary,
              ),
            ),
          ),
          TextButton.icon(
            onPressed: page < pages ? () => onPageChanged(page + 1) : null,
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.chevron_right, size: 16),
            label: Text(
              tr('Next', 'Suivant'),
              style: const TextStyle(fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }
}
