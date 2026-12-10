// التنفيذ الحقيقي لـ SettingsRepository فوق SupabaseService —
// مرآة `apiSettings.ts` + `apiBrandLogo.ts` + `deleteAccount.ts`
// في الويب. (F2-T4 سلّم الواجهة والوهمي والواجهات فقط؛ هذا التنفيذ
// يُقفل الباقي — F3-T15 احتاجه حيًا لرفع الشعار وكتابة الماسكوت.)
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/data/auth_gateway.dart';
import 'package:mister/features/settings/data/settings_repository.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart';

/// أعمدة `teacher_settings` — `SETTINGS_COLS` في `apiShared.ts` حرفيًا.
const String settingsCols =
    'teacher_id, whatsapp_template, center_share_percent, reminder_minutes, '
    'theme, brand_name, brand_logo_path, brand_accent, '
    'push_daily_digest_enabled, push_daily_digest_time, '
    'push_daily_digest_last_sent_on, mascot_accessory, show_mascot, '
    'portal_link_ttl_days, portal_guardian_show_attendance, '
    'portal_guardian_show_scores, portal_guardian_show_notes, '
    'portal_guardian_show_money, portal_guardian_show_groups, '
    'portal_student_show_schedule, portal_student_show_homework, '
    'portal_student_show_grades, portal_student_show_money, '
    'portal_student_show_content, '
    'last_export_at, created_at, updated_at, print_font';

class SettingsRepositoryImpl implements SettingsRepository {
  SettingsRepositoryImpl(this._supabase, this._auth);

  final SupabaseService _supabase;
  final AuthGateway _auth;

  @override
  Future<TeacherSettings> get(String teacherId) async {
    final rows = await _supabase.select(
      'teacher_settings',
      columns: settingsCols,
      filters: {'teacher_id': teacherId},
    );
    if (rows.isEmpty) throw AppError.noTeacher();
    return TeacherSettings.fromJson(rows.first);
  }

  @override
  Future<void> update(String teacherId, TeacherSettingsInput input) async {
    final normalized = input.normalized();
    final errorKey = validateTeacherSettingsInput(normalized, teacherId);
    if (errorKey != null) {
      throw AppError(kind: AppErrorKind.validation, arbKey: errorKey);
    }
    // أعمدة `updateTeacherSettings` في الويب — بلا أعمدة البوابات
    // أبدًا (v2.2 — بند 9: لها `updatePortalAccess` المنفصلة)،
    // وبلا digest/print_font عند غيابهما في الدخل (إبقاء الحالي).
    await _supabase.upsertRow(
      'teacher_settings',
      {
        'teacher_id': teacherId,
        'whatsapp_template': normalized.whatsappTemplate,
        'center_share_percent': normalized.centerSharePercent,
        'reminder_minutes': normalized.reminderMinutes,
        'theme': normalized.theme.toJson(),
        'brand_name': normalized.brandName,
        'brand_logo_path': normalized.brandLogoPath,
        'brand_accent': normalized.brandAccent,
        if (normalized.pushDailyDigestEnabled != null)
          'push_daily_digest_enabled': normalized.pushDailyDigestEnabled,
        if (normalized.pushDailyDigestTime != null)
          'push_daily_digest_time': normalized.pushDailyDigestTime,
        if (normalized.printFont != null) 'print_font': normalized.printFont,
      },
      onConflict: 'teacher_id',
    );
  }

  @override
  Future<void> updatePortalAccess(
    String teacherId,
    PortalAccessSettings access,
  ) async {
    // `accessSettingsToColumns` في الويب حرفيًا — الشكل كله دفعة
    // واحدة، و`ttlDays` مضبوط 1..365.
    await _supabase.updateRow(
      'teacher_settings',
      {
        'portal_link_ttl_days': clampTtlDays(access.ttlDays),
        'portal_guardian_show_attendance':
            access.guardian[GuardianSection.attendance] ?? true,
        'portal_guardian_show_scores':
            access.guardian[GuardianSection.scores] ?? true,
        'portal_guardian_show_notes':
            access.guardian[GuardianSection.notes] ?? true,
        'portal_guardian_show_money':
            access.guardian[GuardianSection.money] ?? true,
        'portal_guardian_show_groups':
            access.guardian[GuardianSection.groups] ?? true,
        'portal_student_show_schedule':
            access.student[StudentSection.schedule] ?? true,
        'portal_student_show_homework':
            access.student[StudentSection.homework] ?? true,
        'portal_student_show_grades':
            access.student[StudentSection.grades] ?? true,
        'portal_student_show_money':
            access.student[StudentSection.money] ?? true,
        'portal_student_show_content':
            access.student[StudentSection.content] ?? true,
      },
      filters: {'teacher_id': teacherId},
    );
  }

  @override
  Future<DeleteAccountReport> deleteMyAccount({
    required String password,
    required String confirmationEmail,
  }) async {
    // تدفق `deleteAccount.ts` حرفيًا: مطابقة التأكيد محليًا أولًا
    // (trim + بلا حساسية لحالة الأحرف — نفس مطابقة الخادم)، ثم
    // إعادة مصادقة، ثم RPC الحذف الناعم، ثم تحقق صارم من التقرير.
    final email = _auth.currentUserEmail;
    if (email == null) {
      throw const AppError(
        kind: AppErrorKind.auth,
        arbKey: 'settings_delete_account_not_authenticated',
      );
    }
    if (isDemoEmail(email)) {
      throw const AppError(
        kind: AppErrorKind.permission,
        arbKey: 'settings_delete_account_demo_blocked',
      );
    }
    if (confirmationEmail.trim().toLowerCase() != email.toLowerCase()) {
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
    try {
      await _auth.signInWithPassword(email: email, password: password);
    } on AppError {
      throw const AppError(
        kind: AppErrorKind.auth,
        arbKey: 'settings_delete_account_failed',
      );
    }
    final Map<String, dynamic>? data;
    try {
      data = await _supabase.rpc(
        'delete_my_teacher_account',
        {'p_confirmation': confirmationEmail},
      );
    } on AppError {
      throw const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'settings_delete_account_failed',
      );
    }
    final report = DeleteAccountReport.tryParse(data);
    if (report == null) {
      throw const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'settings_delete_account_bad_report',
      );
    }
    return report;
  }

  @override
  Future<String> uploadBrandLogo(
    String teacherId, {
    required List<int> bytes,
    required String contentType,
  }) async {
    // `uploadBrandLogo` في `apiBrandLogo.ts` حرفيًا.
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
    final rows = await _supabase.select(
      'teacher_settings',
      columns: 'brand_logo_path',
      filters: {'teacher_id': teacherId},
    );
    final oldPath =
        rows.isEmpty ? null : rows.first['brand_logo_path'] as String?;
    final path = '$teacherId/logo.$ext';
    try {
      // v3.10: مسار الشعار وحده بـ upsert:true (استبدال فوق نفس المسار).
      await _supabase.uploadBytes(
        brandBucket,
        path,
        bytes,
        contentType,
        upsert: true,
      );
    } on AppError {
      throw const AppError(
        kind: AppErrorKind.network,
        arbKey: 'settings_settings_api_logo_upload_failed_api',
      );
    }
    await _supabase.upsertRow(
      'teacher_settings',
      {'teacher_id': teacherId, 'brand_logo_path': path},
      onConflict: 'teacher_id',
    );
    if (oldPath != null && oldPath != path) {
      // تنظيف الملف القديم best-effort — فشله لا يلغي نجاح الاستبدال.
      try {
        await _supabase.removeStorageFiles(brandBucket, [oldPath]);
      } catch (_) {
        // best-effort كما في الويب حرفيًا.
      }
    }
    return path;
  }

  @override
  Future<void> removeBrandLogo(String teacherId) async {
    // `removeBrandLogo` في الويب حرفيًا: تصفير المسار أولًا ثم حذف
    // الملف best-effort.
    final rows = await _supabase.select(
      'teacher_settings',
      columns: 'brand_logo_path',
      filters: {'teacher_id': teacherId},
    );
    final path = rows.isEmpty ? null : rows.first['brand_logo_path'] as String?;
    await _supabase.upsertRow(
      'teacher_settings',
      {'teacher_id': teacherId, 'brand_logo_path': null},
      onConflict: 'teacher_id',
    );
    if (path != null) {
      try {
        await _supabase.removeStorageFiles(brandBucket, [path]);
      } catch (_) {
        // best-effort كما في الويب حرفيًا.
      }
    }
  }

  @override
  Future<void> updateMascotVisibility(
    String teacherId, {
    required bool visible,
  }) async {
    // upsert جزئي بعمود واحد — مرآة `updateMascotVisibility` حرفيًا.
    await _supabase.upsertRow(
      'teacher_settings',
      {'teacher_id': teacherId, 'show_mascot': visible},
      onConflict: 'teacher_id',
    );
  }

  @override
  Future<void> updateTheme(String teacherId, SettingsTheme theme) async {
    // upsert جزئي بعمود المظهر وحده — اختيار المظهر في الويب
    // يطبّق فورًا ويُحفظ في الحساب معه.
    await _supabase.upsertRow(
      'teacher_settings',
      {'teacher_id': teacherId, 'theme': theme.toJson()},
      onConflict: 'teacher_id',
    );
  }

  @override
  Future<void> updatePrintFont(String teacherId, String? printFont) async {
    if (printFont != null && !isPrintFontKey(printFont)) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'settings_settings_api_print_font_invalid',
      );
    }
    // upsert جزئي بعمود خط الطباعة وحده — مرآة PrintFontCard.
    await _supabase.upsertRow(
      'teacher_settings',
      {'teacher_id': teacherId, 'print_font': printFont},
      onConflict: 'teacher_id',
    );
  }
}
