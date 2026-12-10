import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/networking/dio_client.dart';
import '../../quran_reader/application/path_order.dart';
import 'learn_models.dart';

class LearnRepository {
  LearnRepository(this._dio);
  final Dio _dio;

  Future<LearnSummary> fetch(PathOrder order) async {
    final resp = await _dio
        .get('/learn/', queryParameters: {'order': order.apiValue});
    return LearnSummary.fromJson((resp.data as Map).cast<String, dynamic>());
  }
}

final learnRepositoryProvider = Provider<LearnRepository>((ref) {
  return LearnRepository(ref.watch(dioProvider));
});

/// Review count and the lesson to continue, for the learner's chosen order.
/// Reloads when the order changes; refresh with `ref.invalidate`.
final learnSummaryProvider = FutureProvider<LearnSummary>((ref) async {
  final order = await ref.watch(pathOrderProvider.future);
  return ref.watch(learnRepositoryProvider).fetch(order);
});
