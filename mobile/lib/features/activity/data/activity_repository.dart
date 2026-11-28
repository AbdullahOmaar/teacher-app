import 'package:mister/features/activity/domain/models/activity.dart';

/// عقود فيز 2 v2.0 (§8-2) — واجهة ActivityRepository (activity/api.ts).
/// ملاحظة عقد: قراءة الويب (fetchActivityLog) تقبل فلاتر خادمية
/// (نوع/فاعل/مدى/بحث)؛ العقد v2.0 يعرّف القراءة بلا فلاتر — فأي تصفية
/// في الواجهة تُطبَّق محليًا على الصفحة المجلوبة.
abstract class ActivityRepository {
  Future<List<ActivityLogItem>> list(String teacherId, {int limit = 100});
  Future<List<ActivityActorOption>> actors(String teacherId);
}
