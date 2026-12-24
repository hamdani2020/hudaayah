import '../data/surah_models.dart';

/// Filter chips on the Read tab. `bookmarked` has no data yet and shows all.
const surahFilters = ['All', 'Makki', 'Madani', 'Bookmarked'];

/// Search by English name or meaning, then apply the chip filter.
/// Order is kept; sorting happens before or after, in `sortSurahs`.
List<SurahSummary> filterSurahs(
  List<SurahSummary> surahs, {
  String query = '',
  String filter = 'All',
}) {
  final q = query.trim().toLowerCase();
  return [
    for (final s in surahs)
      if ((q.isEmpty ||
              s.nameEn.toLowerCase().contains(q) ||
              s.meaning.toLowerCase().contains(q)) &&
          switch (filter) {
            'Makki' => s.revelationPlace == 'Makki',
            'Madani' => s.revelationPlace == 'Madani',
            _ => true,
          })
        s,
  ];
}
