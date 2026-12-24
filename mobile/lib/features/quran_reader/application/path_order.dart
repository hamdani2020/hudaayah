import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/surah_models.dart';

/// The learner's chosen surah order. One path, two views.
enum PathOrder {
  /// Fewest words first (Al-Fatihah always first).
  shortestFirst,

  /// Surah 1 to 114.
  mushaf;

  /// Parses a stored value; unknown or missing values give [shortestFirst].
  static PathOrder fromStored(String? value) {
    for (final o in PathOrder.values) {
      if (o.name == value) return o;
    }
    return PathOrder.shortestFirst;
  }

  /// Value of the backend `order` query parameter.
  String get apiValue => this == shortestFirst ? 'shortest' : 'mushaf';

  String get label => this == shortestFirst ? 'Shortest first' : 'Mushaf order';
}

class PathOrderNotifier extends AsyncNotifier<PathOrder> {
  static const prefsKey = 'path.order';

  @override
  Future<PathOrder> build() async {
    final prefs = await SharedPreferences.getInstance();
    return PathOrder.fromStored(prefs.getString(prefsKey));
  }

  Future<void> setOrder(PathOrder order) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefsKey, order.name);
    state = AsyncValue.data(order);
  }
}

/// Saved on the phone and shared by the Read and Learn tabs.
final pathOrderProvider =
    AsyncNotifierProvider<PathOrderNotifier, PathOrder>(PathOrderNotifier.new);

/// Returns [surahs] in the chosen order (the input is not changed).
///
/// Shortest first: by word count ascending, ties by Mushaf number, with
/// Al-Fatihah pinned first. A surah without a word count yet goes after the
/// counted ones, in Mushaf order. Mushaf: by number.
List<SurahSummary> sortSurahs(List<SurahSummary> surahs, PathOrder order) {
  final sorted = List<SurahSummary>.of(surahs);
  if (order == PathOrder.mushaf) {
    sorted.sort((a, b) => a.number.compareTo(b.number));
    return sorted;
  }
  int rank(SurahSummary s) => s.number == 1 ? 0 : 1;
  sorted.sort((a, b) {
    final pinned = rank(a).compareTo(rank(b));
    if (pinned != 0) return pinned;
    final aw = a.wordCount, bw = b.wordCount;
    if (aw != null && bw != null) {
      final byWords = aw.compareTo(bw);
      if (byWords != 0) return byWords;
    } else if (aw != null) {
      return -1;
    } else if (bw != null) {
      return 1;
    }
    return a.number.compareTo(b.number);
  });
  return sorted;
}

/// The surah the learner last opened, kept on the phone (for the Read banner).
class LastReadSurahNotifier extends AsyncNotifier<int?> {
  static const prefsKey = 'reader.last_surah';

  @override
  Future<int?> build() async {
    final prefs = await SharedPreferences.getInstance();
    final n = prefs.getInt(prefsKey);
    return (n != null && n >= 1 && n <= 114) ? n : null;
  }

  Future<void> set(int surah) async {
    if (state.valueOrNull == surah) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(prefsKey, surah);
    state = AsyncValue.data(surah);
  }
}

final lastReadSurahProvider =
    AsyncNotifierProvider<LastReadSurahNotifier, int?>(LastReadSurahNotifier.new);
