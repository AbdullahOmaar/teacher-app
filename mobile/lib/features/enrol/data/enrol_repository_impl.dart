import 'package:mister/core/data/services.dart';
import 'package:mister/core/data/supabase_service.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/enrol/data/enrol_repository.dart';
import 'package:mister/features/enrol/domain/enrol_models.dart';

/// تنفيذ EnrolRepository — مرآة `src/features/enrol/api.ts`
/// حرفيًا (أعمدة الاستعلامات + upsert على `teacher_id` +
/// التوكن الخام يُعرض مرة واحدة فقط عند التوليد).
/// الأخطاء: الشبكة/المهلة وغياب المخطط يُعادان كما هما، والباقي
/// خطأ بمفتاح ARB (الويب يعرض نص الخطأ الخام — الموبايل يمنع
/// النص الخام من الوصول للواجهة بقاعدة البيت).
class EnrolRepositoryImpl implements EnrolRepository {
  EnrolRepositoryImpl(this._service);

  final SupabaseService _service;

  static const String linkCols =
      'teacher_id, enabled, last_used_at, created_at, updated_at, token_plain';

  /// أعمدة قبل مهاجرة token_plain (0111) — إعادة قراءة متسامحة.
  static const String linkColsLegacy =
      'teacher_id, enabled, last_used_at, created_at, updated_at';

  AppError _error(AppError e, String fallbackKey) {
    if (e.arbKey == 'common_network_error' ||
        e.arbKey == 'common_timeout' ||
        e.arbKey == 'common_schema_missing') {
      return e;
    }
    return AppError(kind: AppErrorKind.unknown, arbKey: fallbackKey);
  }

  @override
  Future<EnrolmentLink?> myLink(String teacherId) async {
    try {
      List<Map<String, dynamic>> rows;
      try {
        rows = await _service.select(
          'enrolment_links',
          columns: linkCols,
          filters: {'teacher_id': teacherId},
        );
      } on AppError catch (e) {
        if (e.postgresCode != 'PGRST204') rethrow;
        rows = await _service.select(
          'enrolment_links',
          columns: linkColsLegacy,
          filters: {'teacher_id': teacherId},
        );
      }
      if (rows.isEmpty) return null;
      return EnrolmentLink.fromJson(rows.first);
    } on AppError catch (e) {
      throw _error(e, 'enrol_card_create_error');
    }
  }

  @override
  Future<GeneratedEnrolmentLink> generateLink(String teacherId) async {
    final origin = AppConfig.webOrigin;
    if (origin.isEmpty) {
      // بلا أصل ويب مضبوط (prod بلا قيمة حتى التأكيد — قرار
      // الخط أ): لا رابط يُبنى — حالة مصممة لا خطأ خام.
      throw const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'enrol_no_origin',
      );
    }
    final (:rawToken, :tokenHash) = generateEnrolToken();
    try {
      await _service.upsertRow(
        'enrolment_links',
        {
          'teacher_id': teacherId,
          'token_hash': tokenHash,
          'enabled': true,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        onConflict: 'teacher_id',
      );
    } on AppError catch (e) {
      throw _error(e, 'enrol_card_create_error');
    }
    final link = buildEnrolLink(origin, rawToken);
    return GeneratedEnrolmentLink(
        link: link, centreLink: buildCentreLink(link),);
  }

  @override
  Future<void> setEnabled(String teacherId, bool enabled) async {
    try {
      await _service.updateRow(
        'enrolment_links',
        {
          'enabled': enabled,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        filters: {'teacher_id': teacherId},
      );
    } on AppError catch (e) {
      throw _error(e, 'enrol_card_toggle_error');
    }
  }
}
