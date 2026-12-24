import 'package:flutter/material.dart';

import '../../../../app/theme.dart';
import '../../data/learn_models.dart';

/// "Continue" card: the next unfinished lesson in the learner's chosen order.
/// Shared by Home and the Learn tab. Encouraging wording only.
class ContinueCard extends StatelessWidget {
  const ContinueCard({
    super.key,
    required this.lesson,
    required this.surahName,
    required this.onTap,
  });

  final ContinueLesson lesson;

  /// English name of the surah (QF chapter metadata), may be empty.
  final String surahName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final heading = surahName.isNotEmpty ? 'Surah $surahName' : lesson.title;
    return Material(
      color: AppTheme.primaryContainer,
      borderRadius: BorderRadius.circular(AppTheme.radiusXl),
      child: InkWell(
        key: const Key('continue_card'),
        borderRadius: BorderRadius.circular(AppTheme.radiusXl),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppTheme.onPrimary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.play_arrow, color: AppTheme.onPrimary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Continue',
                        style: textTheme.labelMedium
                            ?.copyWith(color: AppTheme.onPrimary)),
                    Text(heading,
                        style: textTheme.titleMedium
                            ?.copyWith(color: AppTheme.onPrimary)),
                    Text(
                      '${lesson.ayahRange} • '
                      '${lesson.isInProgress ? 'In progress' : 'Up next'}',
                      style: textTheme.labelMedium?.copyWith(
                          color: AppTheme.onPrimary.withValues(alpha: 0.85)),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppTheme.onPrimary),
            ],
          ),
        ),
      ),
    );
  }
}
