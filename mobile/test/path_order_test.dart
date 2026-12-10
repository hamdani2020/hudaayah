import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hudaayah/features/quran_reader/application/path_order.dart';
import 'package:hudaayah/features/quran_reader/application/surah_filter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fakes.dart';

List<int> numbers(Iterable s) => [for (final x in s) x.number as int];

void main() {
  group('sortSurahs', () {
    test('shortest first: by words, Al-Fatihah pinned first', () {
      final sorted = sortSurahs(sampleSurahs(), PathOrder.shortestFirst);
      // Fatihah (29 words) is pinned though 108/112/114 are shorter.
      expect(numbers(sorted), [1, 108, 112, 114, 3, 2]);
    });

    test('ties break by Mushaf number', () {
      final tied = [
        surah(110, words: 19),
        surah(109, words: 19),
        surah(111, words: 19),
      ];
      expect(numbers(sortSurahs(tied, PathOrder.shortestFirst)), [109, 110, 111]);
    });

    test('Al-Fatihah stays first even if another surah is shorter', () {
      final s = [surah(108, words: 5), surah(1, words: 29)];
      expect(numbers(sortSurahs(s, PathOrder.shortestFirst)), [1, 108]);
    });

    test('surahs without a word count come after counted ones, in Mushaf order', () {
      final s = [surah(5), surah(112, words: 15), surah(4), surah(1, words: 29)];
      expect(numbers(sortSurahs(s, PathOrder.shortestFirst)), [1, 112, 4, 5]);
    });

    test('with no counts at all: Al-Fatihah, then Mushaf order', () {
      final s = [surah(3), surah(2), surah(1)];
      expect(numbers(sortSurahs(s, PathOrder.shortestFirst)), [1, 2, 3]);
    });

    test('Mushaf order is surah 1 to 114', () {
      expect(numbers(sortSurahs(sampleSurahs().reversed.toList(), PathOrder.mushaf)),
          [1, 2, 3, 108, 112, 114]);
    });

    test('does not change its input', () {
      final input = sampleSurahs().reversed.toList();
      final before = numbers(input);
      sortSurahs(input, PathOrder.mushaf);
      expect(numbers(input), before);
    });
  });

  group('filterSurahs', () {
    test('search by English name or meaning, case-insensitive', () {
      expect(numbers(filterSurahs(sampleSurahs(), query: 'baq')), [2]);
      expect(numbers(filterSurahs(sampleSurahs(), query: 'MANKIND')), [114]);
      expect(numbers(filterSurahs(sampleSurahs(), query: '  ')), hasLength(6));
    });

    test('Makki and Madani chips; Bookmarked shows all', () {
      expect(numbers(filterSurahs(sampleSurahs(), filter: 'Madani')), [2, 3]);
      expect(numbers(filterSurahs(sampleSurahs(), filter: 'Makki')),
          [1, 108, 112, 114]);
      expect(numbers(filterSurahs(sampleSurahs(), filter: 'Bookmarked')), hasLength(6));
    });

    test('there is no Juz chip', () {
      expect(surahFilters, ['All', 'Makki', 'Madani', 'Bookmarked']);
    });

    test('sort and filter combine: Makki, shortest first', () {
      final result = filterSurahs(
        sortSurahs(sampleSurahs(), PathOrder.shortestFirst),
        filter: 'Makki',
      );
      expect(numbers(result), [1, 108, 112, 114]);
      final madani = filterSurahs(
        sortSurahs(sampleSurahs(), PathOrder.shortestFirst),
        filter: 'Madani',
      );
      expect(numbers(madani), [3, 2]);
    });
  });

  group('PathOrder setting', () {
    test('defaults to shortest first and parses stored values', () {
      expect(PathOrder.fromStored(null), PathOrder.shortestFirst);
      expect(PathOrder.fromStored('nonsense'), PathOrder.shortestFirst);
      expect(PathOrder.fromStored('mushaf'), PathOrder.mushaf);
      expect(PathOrder.shortestFirst.apiValue, 'shortest');
      expect(PathOrder.mushaf.apiValue, 'mushaf');
    });

    test('is saved on the phone and survives a restart', () async {
      SharedPreferences.setMockInitialValues({});
      final first = ProviderContainer();
      addTearDown(first.dispose);
      expect(await first.read(pathOrderProvider.future), PathOrder.shortestFirst);
      await first.read(pathOrderProvider.notifier).setOrder(PathOrder.mushaf);

      // A new container is a new app launch, reading the same saved prefs.
      final second = ProviderContainer();
      addTearDown(second.dispose);
      expect(await second.read(pathOrderProvider.future), PathOrder.mushaf);
    });

    test('last read surah is saved and ignores out-of-range values', () async {
      SharedPreferences.setMockInitialValues({'reader.last_surah': 200});
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(await c.read(lastReadSurahProvider.future), isNull);
      await c.read(lastReadSurahProvider.notifier).set(78);
      final d = ProviderContainer();
      addTearDown(d.dispose);
      expect(await d.read(lastReadSurahProvider.future), 78);
    });
  });
}
