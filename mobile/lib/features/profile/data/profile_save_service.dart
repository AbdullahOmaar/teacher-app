import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/profile/data/handle_service.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/data/profile_repository.dart';
import 'package:mister/features/profile/data/profile_validators.dart';

/// تنسيق حفظ الملف العام — مرآة onSave في ProfileManagePage (الويب)
/// حرفيًا: غلاف → فحص إتاحة → ادعاء (0085) أو مسار سلاج قديم (0074)
/// → upsert بالاسم النهائي. الريبو يبقى نقيًا (يأخذ الاسم النهائي)
/// والتنسيق هنا في خدمة صغيرة يستدعيها الـViewModel (توصية §14-س6).
/// يرجع الاسم النهائي المحفوظ (finalSlug).
/// تبني فوق الريبو والخدمة فيُستبدلان بالوهميين تلقائيًا في وضع
/// USE_FAKE_DATA — بلا override خاص لهذه الخدمة.
class ProfileSaveService {
  ProfileSaveService(this._repository, this._handleService);

  final ProfileRepository _repository;
  final HandleService _handleService;

  Future<String> saveProfile({
    required String teacherId,
    required String typedHandle,
    String? headline,
    String? bio,
    String? coverImageUrl,
    required bool isPublic,
  }) async {
    // 1) الغلاف أولًا: القيمة المقصوصة غير الفارغة لازم تمرّ
    // isValidCoverUrl (≤500 + رابط آمن).
    final coverTrimmed = (coverImageUrl ?? '').trim();
    if (coverTrimmed.isNotEmpty && !isValidCoverUrl(coverTrimmed)) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'profile_err_url_invalid',
      );
    }

    // 2) فحص الإتاحة — فشل شبكة عابر: الفحص لا يحكم؛ المسار
    // القديم يحفظ كما كان (مرآة try/catch في الويب).
    HandleAvailability? availability;
    try {
      availability = await _handleService.checkHandleAvailability(typedHandle);
    } catch (_) {
      availability = null;
    }

    late final String finalSlug;
    if (availability == null) {
      // 3أ) المسار القديم (0074 — قبل تطبيق 0085): تطبيع السلاج
      // والتحقق منه، ثم فحص ودود (فشله لا يمنع — الحفظ هو الحاكم).
      finalSlug = await _legacySlug(teacherId, typedHandle);
    } else {
      // 3ب) مسار الاسم (0085): القيمة المفحوصة والمُدّعاة هي القيمة
      // المرئية في الحقل كما هي (MR-D42 — بلا تنقية صامتة).
      if (!isValidHandle(typedHandle)) {
        throw const AppError(
          kind: AppErrorKind.validation,
          arbKey: 'profile_err_slug_invalid',
        );
      }
      if (isReservedHandle(typedHandle)) {
        throw const AppError(
          kind: AppErrorKind.validation,
          arbKey: 'profile_err_slug_reserved',
        );
      }
      if (!availability.available &&
          availability.reason != HandleAvailabilityReason.ownCurrent &&
          availability.reason != HandleAvailabilityReason.ownReleased) {
        throw AppError(
          kind: AppErrorKind.validation,
          arbKey: switch (availability.reason) {
            HandleAvailabilityReason.reserved => 'profile_err_slug_reserved',
            HandleAvailabilityReason.invalid => 'profile_err_slug_invalid',
            _ => 'profile_err_slug_taken',
          },
        );
      }
      try {
        finalSlug = await _handleService.claimHandle(teacherId, typedHandle);
      } on AppError catch (e) {
        if (e.arbKey == 'common_schema_missing') {
          // الدالة اختفت بين الفحص والادعاء — رجوع للمسار القديم.
          finalSlug = await _legacySlug(teacherId, typedHandle);
        } else {
          rethrow;
        }
      }
    }

    // 4) الـupsert بالاسم النهائي (الفارغ بعد القصّ ⇒ null).
    await _repository.upsertProfile(
      teacherId,
      ProfileUpsertInput(
        slug: finalSlug,
        headline: _nullIfBlank(headline),
        bio: _nullIfBlank(bio),
        coverImageUrl: coverTrimmed.isEmpty ? null : coverTrimmed,
        isPublic: isPublic,
      ),
    );
    return finalSlug;
  }

  /// المسار القديم (0074): تطبيع السلاج + تحقق + فحص ودود.
  /// فشل الفحص الودود (شبكة) لا يمنع — الحفظ نفسه هو الحاكم
  /// بقيد التفرد (مرآة try/catch في الويب — والرفض المحدد
  /// «مستخدم» يُرمى خارج الـtry حتى لا يُبتلع).
  Future<String> _legacySlug(String teacherId, String typedHandle) async {
    final legacy = normalizeProfileSlug(typedHandle);
    if (!isValidProfileSlug(legacy)) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'profile_err_slug_invalid',
      );
    }
    var taken = false;
    try {
      taken = await _repository.isSlugTakenByOther(teacherId, legacy);
    } catch (_) {
      taken = false;
    }
    if (taken) {
      throw const AppError(
        kind: AppErrorKind.conflict,
        arbKey: 'profile_err_slug_taken',
      );
    }
    return legacy;
  }

  String? _nullIfBlank(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
