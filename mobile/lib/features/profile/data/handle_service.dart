import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/data/profile_validators.dart';

/// واجهة خدمة الاسم العام — عقود v3.3 §9-3 (F3-T4 — خط أ).
/// الادعاء والفحص عبر دالتَي الخادم handle_availability /
/// set_teacher_handle — الخادم هو الحاكم (التفرد + الشاهد الدائم +
/// المحجوزات خادمياً)، والعميل يعرض الأسباب برسائل محددة.
abstract class HandleService {
  /// فحص إتاحة اسم عند الخادم. يرجع null عندما تكون الدالة غائبة
  /// (0085 غير مطبّقة بعد — `common_schema_missing`) — المتصل يخفي
  /// المنتقي بدل عرض حالة كاذبة. أي خطأ آخر يصعد كما هو.
  Future<HandleAvailability?> checkHandleAvailability(String handle);

  /// ادعاء/تغيير/استرجاع اسم مستخدم لسنتر يملكه المستخدم الحالي عبر
  /// set_teacher_handle. يرجع الاسم المُدّعى. غياب الدالة (قبل 0085)
  /// يرمي AppError ‏`common_schema_missing` — المتصل يميّزه ويسقط
  /// للمسار القديم بدل أي خطأ خام.
  Future<String> claimHandle(String teacherId, String handle);
}

class HandleServiceImpl implements HandleService {
  HandleServiceImpl(this._service);

  final SupabaseService _service;

  @override
  Future<HandleAvailability?> checkHandleAvailability(String handle) async {
    try {
      final data = await _service.rpc(
        'handle_availability',
        {'p_handle': normalizeHandleInput(handle)},
      );
      return parseHandleAvailability(data);
    } on AppError catch (e) {
      // غياب دالة 0085 = الميزة نائمة — null (مرآة الويب).
      // أي خطأ آخر (شبكة/صلاحيات/…) يصعد كما هو.
      if (e.arbKey == 'common_schema_missing') return null;
      rethrow;
    }
  }

  @override
  Future<String> claimHandle(String teacherId, String handle) async {
    final normalized = normalizeHandleInput(handle);
    try {
      final data = await _service.rpc('set_teacher_handle', {
        'p_teacher_id': teacherId,
        'p_handle': normalized,
      });
      final claimed = data?['handle'];
      return claimed is String ? claimed : normalized;
    } on AppError catch (e) {
      // غياب الدالة يصعد كما هو — المتصل يميّزه بـ common_schema_missing.
      if (e.arbKey == 'common_schema_missing') rethrow;
      // سباق تفرد على القيد (23505) = الاسم اتّخد بين الفحص والادعاء.
      if (e.arbKey == 'common_duplicate_entry') {
        throw const AppError(
          kind: AppErrorKind.conflict,
          arbKey: 'profile_err_slug_taken',
        );
      }
      // الشبكة/المهلة والصلاحيات تُعاد كما هي (رسائل مصممة).
      if (e.arbKey == 'common_network_error' ||
          e.arbKey == 'common_timeout' ||
          e.arbKey == 'common_no_permission' ||
          // رفض بوابة التفعيل 0091 يصعد بمفتاحه المصمم — شاشة
          // الإكمال تحفظ الاسم معلّقًا عنده (D121) بدل خطأ عام.
          e.arbKey == 'common_account_not_activated') {
        rethrow;
      }
      // قيد معروف في طبقة الخدمة: رسائل الرفض الخادمية
      // (handle_taken / handle_reserved / handle_invalid) تُمحى عند
      // التعيين (تبقى common_unexpected_error) فلا تمييز لها هنا —
      // والفحص المسبق (checkHandleAvailability) أعطى السبب المحدد
      // أصلًا؛ وسباق الادعاء النادر يرجع خطأ حفظ عامًا.
      throw const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'profile_err_save_generic',
      );
    }
  }
}
