import 'package:mister/core/data/fake_database.dart';
import 'package:mister/features/activity/data/activity_repository.dart';
import 'package:mister/features/activity/domain/models/activity.dart';

/// تنفيذ وهمي لـ ActivityRepository بنفس واجهة عقد v2.0 §8-2 حرفيًا —
/// لوضع تطوير الواجهة (USE_FAKE_DATA) فقط.
class FakeActivityRepository implements ActivityRepository {
  FakeActivityRepository([FakeDatabase? db])
      : _db = db ?? FakeDatabase.instance;

  final FakeDatabase _db;

  Future<void> _delay() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  @override
  Future<List<ActivityLogItem>> list(
    String teacherId, {
    int limit = 100,
  }) async {
    await _delay();
    final items = List.of(_db.activityLog)
      // الأحدث أولًا — كالويب.
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items.take(limit).toList();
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
