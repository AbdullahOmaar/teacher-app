import 'package:mister/features/activity/domain/models/activity.dart';

/// عقود فيز 2 v2.2 (§8-2) — واجهة ActivityRepository (activity/api.ts).
/// القراءة بفلاتر خادمية كما في fetchActivityLog في الويب
/// (نوع/فاعل/مدى/بحث/حد — الافتراضي 200).
abstract class ActivityRepository {
  Future<List<ActivityLogItem>> list(
    String teacherId, {
    ActivityFilters filters = const ActivityFilters(),
  });
  Future<List<ActivityActorOption>> actors(String teacherId);
}
