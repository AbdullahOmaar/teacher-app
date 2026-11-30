import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/profile/data/handle_service.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/data/profile_validators.dart';

/// التنفيذ الوهمي لخدمة الاسم (وضع USE_FAKE_DATA) — نفس واجهة
/// عقد v3.3 §9-3. إتاحة محددة مسبقًا لكل اسم؛ والافتراضي: متاح (ok).
/// `functionsMissing` يحاكي ما قبل 0085: الفحص يرجع null والادعاء
/// يرمي `common_schema_missing` — فيسقط الحفظ للمسار القديم.
class FakeHandleService implements HandleService {
  /// إتاحة محددة مسبقًا — المفتاح الاسم بعد التطبيع.
  final Map<String, HandleAvailability> availability = {};

  /// أسماء مُدّعاة: teacherId ⇒ handle.
  final Map<String, String> claimed = {};

  /// محاكاة غياب دالتَي 0085 (قبل التطبيق عند بوابة التجميد).
  bool functionsMissing = false;

  /// خطأ يُرمى بدل التنفيذ — لفحص مسارات الخطأ في F3-T5.
  Object? errorToThrow;

  void _maybeThrow() {
    final e = errorToThrow;
    if (e != null) throw e;
  }

  @override
  Future<HandleAvailability?> checkHandleAvailability(String handle) async {
    if (functionsMissing) return null;
    _maybeThrow();
    final normalized = normalizeHandleInput(handle);
    return availability[normalized] ??
        HandleAvailability(
          available: true,
          reason: HandleAvailabilityReason.ok,
          handle: normalized,
        );
  }

  @override
  Future<String> claimHandle(String teacherId, String handle) async {
    if (functionsMissing) {
      throw const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'common_schema_missing',
      );
    }
    _maybeThrow();
    final normalized = normalizeHandleInput(handle);
    claimed[teacherId] = normalized;
    return normalized;
  }
}
