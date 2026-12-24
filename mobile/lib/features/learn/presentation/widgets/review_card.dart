import 'package:flutter/material.dart';

import '../../../../app/theme.dart';

/// "N words to review" card. Opens the review session when there is something
/// due; otherwise it only says so, gently.
class ReviewCard extends StatelessWidget {
  const ReviewCard({super.key, required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final due = count > 0;
    return Material(
      color: AppTheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(AppTheme.radiusXl),
      child: InkWell(
        key: const Key('review_card'),
        borderRadius: BorderRadius.circular(AppTheme.radiusXl),
        onTap: due ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: AppTheme.secondaryFixed,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.schedule,
                    color: AppTheme.onSecondaryFixed),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Review', style: textTheme.labelMedium),
                    Text(
                      due
                          ? '$count word${count == 1 ? '' : 's'} to review'
                          : 'No words to review right now',
                      style: textTheme.titleMedium,
                    ),
                  ],
                ),
              ),
              if (due)
                const Icon(Icons.chevron_right,
                    color: AppTheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
