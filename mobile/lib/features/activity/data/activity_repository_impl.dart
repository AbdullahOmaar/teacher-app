import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/activity/data/activity_repository.dart';
import 'package:mister/features/activity/domain/models/activity.dart';
import 'package:mister/l10n/app_localizations.dart';

/// تنفيذ ActivityRepository — مرآة قراءة `src/features/activity/api.ts`
/// في الويب حرفيًا (`fetchActivityLog` + `fetchActivityActors`):
/// أعمدة LOG_COLS نفسها، أحدث أولًا، فلاتر خادمية (نوع/فاعل/مدى
/// تاريخ شامل/بحث ilike على اسم الكيان والفاعل) قبل الحد (200
/// افتراضيًا)، وقائمة الفاعلين من أحدث 500 صف بلا تكرار.
/// الكتابة في ActivityWriter القائم — ليست هنا.
/// الأخطاء: الشبكة/المهلة وغياب المخطط يُعادان كما هما، والباقي
/// `activity_page_load_error` (نمط TeacherFeedbackRepositoryImpl) —
/// لا خطأ خام أبدًا.
class ActivityRepositoryImpl implements ActivityRepository {
  ActivityRepositoryImpl(this._service, this._l10n);

  final SupabaseService _service;
  final AppLocalizations _l10n;

  static const String logCols =
      'id, teacher_id, actor_id, actor_role, actor_name, event_type, '
      'entity_type, entity_id, entity_label, details, created_at';

  AppError _loadError(AppError e) {
    if (e.arbKey == 'common_network_error' ||
        e.arbKey == 'common_timeout' ||
        e.arbKey == 'common_schema_missing') {
      return e;
    }
    return const AppError(
      kind: AppErrorKind.unknown,
      arbKey: 'activity_page_load_error',
    );
  }

  /// تنظيف مصطلح البحث من محارف PostgREST/ILIKE — `sanitizeSearch`
  /// في الويب حرفيًا (تُستبدل بمسافة ثم trim).
  static String sanitizeSearch(String raw) =>
      raw.replaceAll(RegExp(r'[%_,()*\\]'), ' ').trim();

  /// اليوم التالي لـ'YYYY-MM-DD' — `nextDayStr` في الويب (المدى
  /// الشامل يتحول لحدّ `< بداية اليوم التالي`).
  static String nextDayStr(String dateStr) {
    final d = DateTime.parse('${dateStr}T00:00:00');
    final next = DateTime(d.year, d.month, d.day + 1);
    final m = next.month.toString().padLeft(2, '0');
    final day = next.day.toString().padLeft(2, '0');
    return '${next.year}-$m-$day';
  }

  @override
  Future<List<ActivityLogItem>> list(
    String teacherId, {
    ActivityFilters filters = const ActivityFilters(),
  }) async {
    try {
      final term =
          filters.search == null ? '' : sanitizeSearch(filters.search!);
      final rows = await _service.selectFiltered(
        'activity_log',
        columns: logCols,
        filters: {
          'teacher_id': teacherId,
          if (filters.eventType != null)
            'event_type': filters.eventType!.dbValue,
          if (filters.actorId != null) 'actor_id': filters.actorId!,
        },
        gteFilters: {
          if (filters.fromDate != null)
            'created_at': '${filters.fromDate}T00:00:00',
        },
        ltFilters: {
          if (filters.toDate != null)
            'created_at': '${nextDayStr(filters.toDate!)}T00:00:00',
        },
        orIlikeColumns:
            term.isEmpty ? const [] : const ['entity_label', 'actor_name'],
        orIlikeTerm: term.isEmpty ? null : term,
        orderBy: const [(column: 'created_at', ascending: false)],
        limit: filters.limit,
      );
      return rows.map(ActivityLogItem.fromJson).toList();
    } on AppError catch (e) {
      throw _loadError(e);
    }
  }

  @override
  Future<List<ActivityActorOption>> actors(String teacherId) async {
    try {
      final rows = await _service.selectFiltered(
        'activity_log',
        columns: 'actor_id, actor_name, actor_role',
        filters: {'teacher_id': teacherId},
        notNullColumns: const ['actor_id'],
        orderBy: const [(column: 'created_at', ascending: false)],
        limit: 500,
      );
      final seen = <String, ActivityActorOption>{};
      for (final row in rows) {
        final actorId = row['actor_id'] as String?;
        if (actorId == null) continue;
        seen.putIfAbsent(
          actorId,
          () => ActivityActorOption(
            id: actorId,
            name: row['actor_name'] as String? ??
                _l10n.activity_page_user_fallback,
            role: ActivityActorRole.fromDb(
              row['actor_role'] as String? ?? 'owner',
            ),
          ),
        );
      }
      return seen.values.toList();
    } on AppError catch (e) {
      throw _loadError(e);
    }
  }
}
