import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/networking/dio_client.dart';
import 'surah_models.dart';

/// Surah catalog, reader pages and per-surah lessons from the backend.
class SurahRepository {
  SurahRepository(this._dio);
  final Dio _dio;

  Future<List<SurahSummary>> fetchSurahs() async {
    final resp = await _dio.get('/surahs/');
    final list = ((resp.data as Map)['surahs'] as List?) ?? const [];
    return [
      for (final s in list)
        SurahSummary.fromJson((s as Map).cast<String, dynamic>()),
    ];
  }

  Future<SurahPage> fetchAyahs(int surah, {int page = 1}) async {
    final resp =
        await _dio.get('/surahs/$surah/ayahs/', queryParameters: {'page': page});
    return SurahPage.fromJson((resp.data as Map).cast<String, dynamic>());
  }

  Future<List<SurahLesson>> fetchLessons(int surah) async {
    final resp = await _dio.get('/surahs/$surah/lessons/');
    final list = ((resp.data as Map)['lessons'] as List?) ?? const [];
    return [
      for (final l in list)
        SurahLesson.fromJson((l as Map).cast<String, dynamic>()),
    ];
  }
}

final surahRepositoryProvider = Provider<SurahRepository>((ref) {
  return SurahRepository(ref.watch(dioProvider));
});

/// All 114 surahs. Refresh with `ref.invalidate(surahsListProvider)`.
final surahsListProvider = FutureProvider<List<SurahSummary>>((ref) {
  return ref.watch(surahRepositoryProvider).fetchSurahs();
});

/// Published lessons of one surah, loaded when a surah section is opened.
final surahLessonsProvider =
    FutureProvider.family<List<SurahLesson>, int>((ref, surah) {
  return ref.watch(surahRepositoryProvider).fetchLessons(surah);
});
