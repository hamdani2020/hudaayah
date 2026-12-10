import 'package:flutter/material.dart';

import '../../../../app/theme.dart';

/// A single surah row in the Read tab (design-mapping §2, screen 03).
///
/// Presentational only: it renders catalog metadata (number, English name,
/// meaning, ayah count, Arabic *title*) plus lesson progress from
/// lesson counts. It never holds Quran verse text. Nothing is locked: every
/// surah opens in the reader.
class SurahListTile extends StatelessWidget {
  const SurahListTile({
    super.key,
    required this.number,
    required this.name,
    required this.meaning,
    required this.ayahCount,
    required this.revelationPlace,
    required this.arabicTitle,
    required this.publishedLessons,
    required this.completedLessons,
    required this.onTap,
  });

  final int number;
  final String name;
  final String meaning;
  final int ayahCount;
  final String revelationPlace;

  /// Arabic *name* of the surah (catalog metadata, NOT verse text).
  final String arabicTitle;

  /// Published lessons of this surah, and how many the learner completed.
  /// With no published lessons the progress line is hidden.
  final int publishedLessons;
  final int completedLessons;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: AppTheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(AppTheme.radiusXl),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.radiusXl),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Khatim star + surah number.
              SizedBox(
                width: 44,
                height: 44,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Icon(
                      Icons.star,
                      size: 44,
                      color: AppTheme.primaryFixed.withValues(alpha: 0.6),
                    ),
                    Text(
                      '$number',
                      style: textTheme.titleMedium
                          ?.copyWith(color: AppTheme.primary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(name, style: textTheme.titleMedium),
                        ),
                        Text(
                          arabicTitle,
                          textDirection: TextDirection.rtl,
                          style: textTheme.titleMedium
                              ?.copyWith(color: AppTheme.primary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$meaning • $ayahCount Ayahs • $revelationPlace',
                      style: textTheme.labelMedium
                          ?.copyWith(color: AppTheme.onSurfaceVariant),
                    ),
                    if (publishedLessons > 0) ...[
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: (completedLessons / publishedLessons)
                              .clamp(0.0, 1.0),
                          minHeight: 6,
                          backgroundColor: AppTheme.surfaceContainerHigh,
                          valueColor: const AlwaysStoppedAnimation(
                            AppTheme.secondaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$completedLessons of $publishedLessons lessons completed',
                        key: const Key('surah_lessons_progress'),
                        style: textTheme.labelSmall
                            ?.copyWith(color: AppTheme.onSurfaceVariant),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right, color: AppTheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
