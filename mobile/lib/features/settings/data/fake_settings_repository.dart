import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/settings/data/settings_repository.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart';

/// تنفيذ وهمي لـ SettingsRepository بنفس واجهة عقد v2.0 §8-4 حرفيًا —
/// لوضع تطوير الواجهة (USE_FAKE_DATA) فقط.
///
/// يحاكي `apiSettings.ts` + `deleteAccount.ts`:
/// - الحفظ بنفس قواعد التحقق وبنفس ترتيبها (تطبيع ثم تحقق)؛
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
    final access = normalized.portalAccess;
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
      portalLinkTtlDays: access?.ttlDays,
      portalGuardianShowAttendance:
          access?.guardian[GuardianSection.attendance],
      portalGuardianShowScores: access?.guardian[GuardianSection.scores],
      portalGuardianShowNotes: access?.guardian[GuardianSection.notes],
      portalGuardianShowMoney: access?.guardian[GuardianSection.money],
      portalGuardianShowGroups: access?.guardian[GuardianSection.groups],
      portalStudentShowSchedule:
          access?.student[StudentSection.schedule],
      portalStudentShowHomework:
          access?.student[StudentSection.homework],
      portalStudentShowGrades: access?.student[StudentSection.grades],
      portalStudentShowMoney: access?.student[StudentSection.money],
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
      // بلا مقابل في ARB بعد؛ يُعرض الاحتياطي العام حتى يضاف.
      throw const AppError(
        kind: AppErrorKind.conflict,
        arbKey: 'settings_delete_account_already_deleted',
      );
    }
    if (confirmationEmail.trim().toLowerCase() !=
        FakeDatabase.teacherEmail.toLowerCase()) {
      // مفتاح الويب نفسه (`settings.deleteAccountMismatch`) —
      // بلا مقابل في ARB بعد؛ يُعرض الاحتياطي العام حتى يضاف.
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'settings_delete_account_mismatch',
      );
    }
    if (password.isEmpty) {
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
}
