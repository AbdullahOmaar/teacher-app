import 'package:mister/core/data/fake_database.dart';
import 'package:mister/features/activity/data/activity_repository.dart';
import 'package:mister/features/activity/domain/models/activity.dart';

/// تنفيذ وهمي لـ ActivityRepository بنفس واجهة عقد v2.2 §8-2 حرفيًا —
/// لوضع تطوير الواجهة (USE_FAKE_DATA) فقط. الفلاتر تُطبَّق هنا
/// كما يطبّقها fetchActivityLog خادميًا في الويب.
class FakeActivityRepository implements ActivityRepository {
  FakeActivityRepository([FakeDatabase? db])
      : _db = db ?? FakeDatabase.instance;

  final FakeDatabase _db;

  Future<void> _delay() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  @override
  Future<List<ActivityLogItem>> list(
    String teacherId, {
    ActivityFilters filters = const ActivityFilters(),
  }) async {
    await _delay();
    final term = filters.search?.trim().toLowerCase();
    final items = _db.activityLog.where((item) {
      if (filters.eventType != null &&
          item.eventType != filters.eventType!.dbValue) {
        return false;
      }
      if (filters.actorId != null && item.actorId != filters.actorId) {
        return false;
      }
      final day =
          '${item.createdAt.year}-${item.createdAt.month.toString().padLeft(2, '0')}-${item.createdAt.day.toString().padLeft(2, '0')}';
      if (filters.fromDate != null && day.compareTo(filters.fromDate!) < 0) {
        return false;
      }
      if (filters.toDate != null && day.compareTo(filters.toDate!) > 0) {
        return false;
      }
      if (term != null && term.isNotEmpty) {
        // الويب يبحث في entity_label وactor_name (ILIKE) بعد تنظيف
        // محارف PostgREST — هنا مطابقة جزئية بلا حساسية لحالة الأحرف.
        final haystack =
            '${item.entityLabel ?? ''} ${item.actorName ?? ''}'.toLowerCase();
        if (!haystack.contains(term)) return false;
      }
      return true;
    }).toList()
      // الأحدث أولًا — كالويب.
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items.take(filters.limit).toList();
  }

  @override
  Future<List<ActivityActorOption>> actors(String teacherId) async {
    await _delay();
    // تُشتق من أحدث الصفوف كما في fetchActivityActors في الويب.
    final seen = <String, ActivityActorOption>{};
    final sorted = List.of(_db.activityLog)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    for (final item in sorted) {
      final actorId = item.actorId;
      if (actorId == null) continue;
      seen.putIfAbsent(
        actorId,
        () => ActivityActorOption(
          id: actorId,
          name: item.actorName ?? '',
          role: item.actorRole,
        ),
      );
    }
    return seen.values.toList();
  }
}
