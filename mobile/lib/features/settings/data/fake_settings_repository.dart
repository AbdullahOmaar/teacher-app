import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/settings/data/settings_repository.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart';

/// تنفيذ وهمي لـ SettingsRepository بنفس واجهة عقد v2.2 §8-4 حرفيًا —
/// لوضع تطوير الواجهة (USE_FAKE_DATA) فقط.
///
/// يحاكي `apiSettings.ts` + `deleteAccount.ts`:
/// - الحفظ بنفس قواعد التحقق وبنفس ترتيبها (تطبيع ثم تحقق)؛
///   وبلا كتابة لأعمدة البوابات (v2.2 — لها `updatePortalAccess`)؛
/// - كتابة دخول البوابات بالشكل كله مع ضبط `ttl` ‏1..365؛
/// - الحذف: مطابقة التأكيد للبريد (بلا حساسية لحالة الأحرف) ثم
///   تقرير حذف ناعم (‏`deleted_at` من مرساة `FakeDatabase.nowFn`
///   + سماح 30 يومًا + سنتر واحد)؛ وكلمة سر فارغة مرفوضة.
/// - قيد الوهمي الموثّق: أي كلمة سر غير فارغة تُقبل (لا إعادة
///   مصادقة حقيقية في الوهمي — التنفيذ الحقيقي يعيد المصادقة
///   عبر `signInWithPassword` كما في الويب).
class FakeSettingsRepository implements SettingsRepository {
  FakeSettingsRepository([FakeDatabase? db])
      : _db = db ?? FakeDatabase.instance;

  final FakeDatabase _db;

  Future<void> _delay() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  @override
  Future<TeacherSettings> get(String teacherId) async {
    await _delay();
    return _db.teacherSettings;
  }

  @override
  Future<void> update(
    String teacherId,
    TeacherSettingsInput input,
  ) async {
    await _delay();
    final normalized = input.normalized();
    final errorKey = validateTeacherSettingsInput(normalized, teacherId);
    if (errorKey != null) {
      throw AppError(kind: AppErrorKind.validation, arbKey: errorKey);
    }
    final current = _db.teacherSettings;
    // بلا كتابة لأعمدة البوابات (v2.2 — بند 9: لها
    // `updatePortalAccess` المنفصلة).
    _db.teacherSettings = current.copyWith(
      whatsappTemplate: normalized.whatsappTemplate,
      centerSharePercent: normalized.centerSharePercent,
      reminderMinutes: normalized.reminderMinutes,
      theme: normalized.theme,
      brandName: normalized.brandName,
      clearBrandName: normalized.brandName == null,
      brandLogoPath: normalized.brandLogoPath,
      clearBrandLogoPath: normalized.brandLogoPath == null,
      brandAccent: normalized.brandAccent,
      clearBrandAccent: normalized.brandAccent == null,
      pushDailyDigestEnabled: normalized.pushDailyDigestEnabled,
      pushDailyDigestTime: normalized.pushDailyDigestTime,
      // خط الطباعة اختياري في الدخل: غيابه = إبقاء قيمة القاعدة
      // (نمط الويب نفسه) — و`copyWith` يُبقي الحالي عند null.
      printFont: normalized.printFont,
      updatedAt: FakeDatabase.nowFn(),
    );
  }

  @override
  Future<void> updatePortalAccess(
    String teacherId,
    PortalAccessSettings access,
  ) async {
    await _delay();
    final current = _db.teacherSettings;
    // الشكل كله دفعة واحدة كما في `updatePortalAccessSettings`
    // في الويب؛ و`ttlDays` مضبوط 1..365.
    _db.teacherSettings = current.copyWith(
      portalLinkTtlDays: clampTtlDays(access.ttlDays),
      portalGuardianShowAttendance:
          access.guardian[GuardianSection.attendance] ?? true,
      portalGuardianShowScores:
          access.guardian[GuardianSection.scores] ?? true,
      portalGuardianShowNotes: access.guardian[GuardianSection.notes] ?? true,
      portalGuardianShowMoney: access.guardian[GuardianSection.money] ?? true,
      portalGuardianShowGroups:
          access.guardian[GuardianSection.groups] ?? true,
      portalStudentShowSchedule:
          access.student[StudentSection.schedule] ?? true,
      portalStudentShowHomework:
          access.student[StudentSection.homework] ?? true,
      portalStudentShowGrades: access.student[StudentSection.grades] ?? true,
      portalStudentShowMoney: access.student[StudentSection.money] ?? true,
      portalStudentShowContent:
          access.student[StudentSection.content] ?? true,
      updatedAt: FakeDatabase.nowFn(),
    );
  }

  @override
  Future<DeleteAccountReport> deleteMyAccount({
    required String password,
    required String confirmationEmail,
  }) async {
    await _delay();
    if (_db.settingsAccountDeleted) {
      // مفتاح الويب نفسه (`settings.deleteAccountAlreadyDeleted`) —
      // بمفتاح ARB من ملحق v2.2.
      throw const AppError(
        kind: AppErrorKind.conflict,
        arbKey: 'settings_delete_account_already_deleted',
      );
    }
    if (confirmationEmail.trim().toLowerCase() !=
        FakeDatabase.teacherEmail.toLowerCase()) {
      // مفتاح الويب نفسه (`settings.deleteAccountMismatch`) —
      // بمفتاح ARB من ملحق v2.2.
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'settings_delete_account_mismatch',
      );
    }
    if (password.isEmpty) {
      // بلا مقابل في ملحق v2.2 (الحوار يمنع الإرسال أصلًا
      // بكلمة فارغة — فالمفتاح دفاعي فقط، ويُعرض الاحتياطي العام).
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'settings_delete_account_password_empty',
      );
    }
    final deletedAt = FakeDatabase.nowFn();
    _db.settingsAccountDeleted = true;
    return DeleteAccountReport(
      teacherId: FakeDatabase.teacherId,
      softDeleted: true,
      deletedAt: deletedAt,
      purgeAfter: deletedAt.add(const Duration(days: 30)),
      centresMarked: 1,
    );
  }

  // F3-T15 (§9-12 v3.10) — الشعار والماسكوت بنفس تحقق الويب حرفيًا؛
  // «الملفات» ذاكرة محلية للوهمي فقط (لا تخزين حقيقي في هذا الوضع).

  /// بايتات الشعار المرفوع في الوضع الوهمي (للمعاينة في الاختبارات).
  List<int>? fakeLogoBytes;

  @override
  Future<String> uploadBrandLogo(
    String teacherId, {
    required List<int> bytes,
    required String contentType,
  }) async {
    await _delay();
    final ext = brandLogoMimeExt[contentType];
    if (ext == null) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'settings_settings_api_logo_format_invalid',
      );
    }
    if (bytes.length > brandLogoMaxBytes) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'settings_settings_api_logo_too_large',
      );
    }
    final path = '$teacherId/logo.$ext';
    fakeLogoBytes = bytes;
    _db.teacherSettings = _db.teacherSettings.copyWith(
      brandLogoPath: path,
      updatedAt: FakeDatabase.nowFn(),
    );
    return path;
  }

  @override
  Future<void> removeBrandLogo(String teacherId) async {
    await _delay();
    fakeLogoBytes = null;
    _db.teacherSettings = _db.teacherSettings.copyWith(
      clearBrandLogoPath: true,
      updatedAt: FakeDatabase.nowFn(),
    );
  }

  @override
  Future<void> updateMascotVisibility(
    String teacherId, {
    required bool visible,
  }) async {
    await _delay();
    _db.teacherSettings = _db.teacherSettings.copyWith(
      showMascot: visible,
      updatedAt: FakeDatabase.nowFn(),
    );
  }

  @override
  Future<void> updateTheme(String teacherId, SettingsTheme theme) async {
    await _delay();
    _db.teacherSettings = _db.teacherSettings.copyWith(
      theme: theme,
      updatedAt: FakeDatabase.nowFn(),
    );
  }

  @override
  Future<void> updatePrintFont(String teacherId, String? printFont) async {
    await _delay();
    if (printFont != null && !isPrintFontKey(printFont)) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'settings_settings_api_print_font_invalid',
      );
    }
    _db.teacherSettings = _db.teacherSettings.copyWith(
      printFont: printFont,
      updatedAt: FakeDatabase.nowFn(),
    );
  }
}
