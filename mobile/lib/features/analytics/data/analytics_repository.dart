import 'package:mister/features/analytics/domain/models/analytics.dart';

/// عقود فيز 2 v2.0 (§8-3) — واجهة AnalyticsRepository
/// (analytics/api.ts — ‏`fetchAnalytics` تجميعي).
abstract class AnalyticsRepository {
  Future<AnalyticsData> fetch(String teacherId, {required String monthStart});
}
