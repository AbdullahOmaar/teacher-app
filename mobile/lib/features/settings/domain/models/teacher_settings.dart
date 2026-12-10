/// موديلات الإعدادات — من كود الويب حرفيًا (عقود فيز 2 v2.2 §8-4).
///
/// المصادر:
/// - `src/features/settings/apiSettings.ts` — `TeacherSettingsInput` +
///   قواعد التحقق (`updateTeacherSettings`)؛
/// - `src/features/settings/apiShared.ts` — `SETTINGS_COLS` (كل أعمدة
///   `teacher_settings`)؛
/// - `src/features/portal/accounts.ts` — `PortalAccessSettings` +
///   `accessSettingsFromRow`/`accessSettingsToColumns` + `clampTtlDays`؛
/// - `src/features/settings/deleteAccount.ts` — `DeleteAccountReport` +
///   `parseDeleteReport`؛
/// - `src/lib/printFonts.ts` — `PRINT_FONT_KEYS`؛
/// - `src/lib/brand.ts` — `isValidAccent` (`#RRGGBB`).
/// - القيم الافتراضية من المهاجرات: قالب الواتساب/نسبة 0/تذكير 0
///   (0001)، ملخص Push مفعّل 07:30 (0015)، إكسسوار الماسكوت 'none'
///   (0017)، مدة رابط 30 يومًا وأقسام البوابتين ظاهرة (0037).
///
/// ملاحظة عقد (v2.2 — بند 9): كتابة دخول البوابات منفصلة —
/// `SettingsRepository.updatePortalAccess` تكتب الشكل كله؛ و
/// `TeacherSettingsInput` بلا `portalAccess` (أُلغي — كان تفسيرًا
/// غير مصرّح به)، و`update()` لا تكتب أعمدة البوابات أبدًا. والثيم
/// في الويب `'auto'|'light'|'dark'`؛ والموديل هنا يسمّيه
/// `SettingsTheme` (‏`auto` = ثيم النظام).
class TeacherSettings {
  const TeacherSettings({
    required this.teacherId,
    required this.whatsappTemplate,
    required this.centerSharePercent,
    required this.reminderMinutes,
    required this.theme,
    required this.brandName,
    required this.brandLogoPath,
    required this.brandAccent,
    required this.pushDailyDigestEnabled,
    required this.pushDailyDigestTime,
    required this.pushDailyDigestLastSentOn,
    required this.mascotAccessory,
    required this.showMascot,
    required this.portalLinkTtlDays,
    required this.portalGuardianShowAttendance,
    required this.portalGuardianShowScores,
    required this.portalGuardianShowNotes,
    required this.portalGuardianShowMoney,
    required this.portalGuardianShowGroups,
    required this.portalStudentShowSchedule,
    required this.portalStudentShowHomework,
    required this.portalStudentShowGrades,
    required this.portalStudentShowMoney,
    this.portalStudentShowContent = true,
    required this.lastExportAt,
    required this.printFont,
    required this.createdAt,
    required this.updatedAt,
  });

  factory TeacherSettings.fromJson(Map<String, dynamic> json) =>
      TeacherSettings(
        teacherId: json['teacher_id'] as String,
        whatsappTemplate: json['whatsapp_template'] as String,
        centerSharePercent:
            (json['center_share_percent'] as num).toDouble(),
        reminderMinutes: json['reminder_minutes'] as int,
        theme: SettingsTheme.fromJson(json['theme'] as String?),
        brandName: json['brand_name'] as String?,
        brandLogoPath: json['brand_logo_path'] as String?,
        brandAccent: json['brand_accent'] as String?,
        pushDailyDigestEnabled:
            json['push_daily_digest_enabled'] as bool? ?? true,
        pushDailyDigestTime:
            json['push_daily_digest_time'] as String? ?? '07:30',
        pushDailyDigestLastSentOn:
            json['push_daily_digest_last_sent_on'] == null
                ? null
                : DateTime.parse(
                    json['push_daily_digest_last_sent_on'] as String,
                  ),
        mascotAccessory: json['mascot_accessory'] as String? ?? 'none',
        showMascot: json['show_mascot'] as bool? ?? true,
        // أقسام البوابات: الغائب/الشاذ = ظاهر (0037 — نفس
        // `accessSettingsFromRow` في الويب حرفيًا).
        portalLinkTtlDays:
            clampTtlDays(json['portal_link_ttl_days'] as int?),
        portalGuardianShowAttendance:
            json['portal_guardian_show_attendance'] as bool? ?? true,
        portalGuardianShowScores:
            json['portal_guardian_show_scores'] as bool? ?? true,
        portalGuardianShowNotes:
            json['portal_guardian_show_notes'] as bool? ?? true,
        portalGuardianShowMoney:
            json['portal_guardian_show_money'] as bool? ?? true,
        portalGuardianShowGroups:
            json['portal_guardian_show_groups'] as bool? ?? true,
        portalStudentShowSchedule:
            json['portal_student_show_schedule'] as bool? ?? true,
        portalStudentShowHomework:
            json['portal_student_show_homework'] as bool? ?? true,
        portalStudentShowGrades:
            json['portal_student_show_grades'] as bool? ?? true,
        portalStudentShowMoney:
            json['portal_student_show_money'] as bool? ?? true,
        portalStudentShowContent:
            json['portal_student_show_content'] as bool? ?? true,
        lastExportAt: json['last_export_at'] == null
            ? null
            : DateTime.parse(json['last_export_at'] as String),
        printFont: json['print_font'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );

  final String teacherId;
  final String whatsappTemplate;
  final double centerSharePercent;
  final int reminderMinutes;
  final SettingsTheme theme;
  final String? brandName;
  final String? brandLogoPath;
  final String? brandAccent;
  final bool pushDailyDigestEnabled;

  /// وقت الملخص اليومي 'HH:MM' بتوقيت القاهرة.
  final String pushDailyDigestTime;
  final DateTime? pushDailyDigestLastSentOn;
  final String mascotAccessory;
  final bool showMascot;
  final int portalLinkTtlDays;
  final bool portalGuardianShowAttendance;
  final bool portalGuardianShowScores;
  final bool portalGuardianShowNotes;
  final bool portalGuardianShowMoney;
  final bool portalGuardianShowGroups;
  final bool portalStudentShowSchedule;
  final bool portalStudentShowHomework;
  final bool portalStudentShowGrades;
  final bool portalStudentShowMoney;
  final bool portalStudentShowContent;
  final DateTime? lastExportAt;

  /// مفتاح خط الطباعة (`PRINT_FONT_KEYS`) أو null = الافتراضي.
  final String? printFont;
  final DateTime createdAt;
  final DateTime updatedAt;

  TeacherSettings copyWith({
    String? whatsappTemplate,
    double? centerSharePercent,
    int? reminderMinutes,
    SettingsTheme? theme,
    String? brandName,
    bool clearBrandName = false,
    String? brandLogoPath,
    bool clearBrandLogoPath = false,
    String? brandAccent,
    bool clearBrandAccent = false,
    bool? pushDailyDigestEnabled,
    String? pushDailyDigestTime,
    bool? showMascot,
    int? portalLinkTtlDays,
    bool? portalGuardianShowAttendance,
    bool? portalGuardianShowScores,
    bool? portalGuardianShowNotes,
    bool? portalGuardianShowMoney,
    bool? portalGuardianShowGroups,
    bool? portalStudentShowSchedule,
    bool? portalStudentShowHomework,
    bool? portalStudentShowGrades,
    bool? portalStudentShowMoney,
    bool? portalStudentShowContent,
    DateTime? lastExportAt,
    bool clearLastExportAt = false,
    String? printFont,
    DateTime? updatedAt,
  }) =>
      TeacherSettings(
        teacherId: teacherId,
        whatsappTemplate: whatsappTemplate ?? this.whatsappTemplate,
        centerSharePercent: centerSharePercent ?? this.centerSharePercent,
        reminderMinutes: reminderMinutes ?? this.reminderMinutes,
        theme: theme ?? this.theme,
        brandName: clearBrandName ? null : (brandName ?? this.brandName),
        brandLogoPath: clearBrandLogoPath
            ? null
            : (brandLogoPath ?? this.brandLogoPath),
        brandAccent:
            clearBrandAccent ? null : (brandAccent ?? this.brandAccent),
        pushDailyDigestEnabled:
            pushDailyDigestEnabled ?? this.pushDailyDigestEnabled,
        pushDailyDigestTime:
            pushDailyDigestTime ?? this.pushDailyDigestTime,
        pushDailyDigestLastSentOn: pushDailyDigestLastSentOn,
        mascotAccessory: mascotAccessory,
        showMascot: showMascot ?? this.showMascot,
        portalLinkTtlDays: portalLinkTtlDays ?? this.portalLinkTtlDays,
        portalGuardianShowAttendance: portalGuardianShowAttendance ??
            this.portalGuardianShowAttendance,
        portalGuardianShowScores:
            portalGuardianShowScores ?? this.portalGuardianShowScores,
        portalGuardianShowNotes:
            portalGuardianShowNotes ?? this.portalGuardianShowNotes,
        portalGuardianShowMoney:
            portalGuardianShowMoney ?? this.portalGuardianShowMoney,
        portalGuardianShowGroups:
            portalGuardianShowGroups ?? this.portalGuardianShowGroups,
        portalStudentShowSchedule:
            portalStudentShowSchedule ?? this.portalStudentShowSchedule,
        portalStudentShowHomework:
            portalStudentShowHomework ?? this.portalStudentShowHomework,
        portalStudentShowGrades:
            portalStudentShowGrades ?? this.portalStudentShowGrades,
        portalStudentShowMoney:
            portalStudentShowMoney ?? this.portalStudentShowMoney,
        portalStudentShowContent:
            portalStudentShowContent ?? this.portalStudentShowContent,
        lastExportAt: clearLastExportAt
            ? null
            : (lastExportAt ?? this.lastExportAt),
        // خط الطباعة اختياري: null في الدخل = إبقاء الحالي.
        printFont: printFont ?? this.printFont,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
}

/// ثيم المدرس كما في الويب (`ThemeMode` — ‏`useTheme`).
enum SettingsTheme {
  auto,
  light,
  dark;

  static SettingsTheme fromJson(String? raw) => switch (raw) {
        'light' => SettingsTheme.light,
        'dark' => SettingsTheme.dark,
        _ => SettingsTheme.auto,
      };

  String toJson() => name;
}

/// دخل حفظ الإعدادات — `TeacherSettingsInput` في
/// `apiSettings.ts` حرفيًا. الحقول الاختيارية: غيابها = إبقاء قيمة
/// القاعدة. (v2.2: بلا `portalAccess` — كتابة دخول البوابات عبر
/// `updatePortalAccess` المنفصلة.)
class TeacherSettingsInput {
  const TeacherSettingsInput({
    required this.whatsappTemplate,
    required this.centerSharePercent,
    required this.reminderMinutes,
    required this.theme,
    required this.brandName,
    required this.brandLogoPath,
    required this.brandAccent,
    this.pushDailyDigestEnabled,
    this.pushDailyDigestTime,
    this.printFont,
  });

  final String whatsappTemplate;
  final double centerSharePercent;
  final int reminderMinutes;
  final SettingsTheme theme;
  final String? brandName;
  final String? brandLogoPath;
  final String? brandAccent;
  final bool? pushDailyDigestEnabled;
  final String? pushDailyDigestTime;
  final String? printFont;

  /// تطبيع كما في `updateTeacherSettings` قبل التحقق: القالب يُقصّ،
  /// والاسم الفارغ = null (افتراضي)، واللهجة تُقصّ وتُصغَّر، ومسار
  /// الشعار الفارغ = null.
  TeacherSettingsInput normalized() {
    final brand = brandName?.trim();
    final accent = brandAccent?.trim().toLowerCase();
    final logo = brandLogoPath?.trim();
    return TeacherSettingsInput(
      whatsappTemplate: whatsappTemplate.trim(),
      centerSharePercent: centerSharePercent,
      reminderMinutes: reminderMinutes,
      theme: theme,
      brandName: (brand == null || brand.isEmpty) ? null : brand,
      brandLogoPath: (logo == null || logo.isEmpty) ? null : logo,
      brandAccent: (accent == null || accent.isEmpty) ? null : accent,
      pushDailyDigestEnabled: pushDailyDigestEnabled,
      pushDailyDigestTime: pushDailyDigestTime,
      printFont: printFont,
    );
  }
}

/// قيم التذكير المسموحة — `REMINDER_VALUES` في `apiSettings.ts`.
const List<int> reminderValues = [0, 15, 30, 60];

// ---------------------------------------------------------------------------
// شعار الهوية — `src/lib/brand.ts` حرفيًا (مهاجرة 0008): bucket عام
// القراءة، والمسار دائمًا `<teacher_id>/logo.<ext>`.
// ---------------------------------------------------------------------------

/// Bucket شعارات الهوية — `BRAND_BUCKET`.
const String brandBucket = 'brand-logos';

/// أقصى حجم لملف الشعار (2MB — يفرضه الـbucket خادميًا أيضًا).
const int brandLogoMaxBytes = 2 * 1024 * 1024;

/// أنواع الصور المقبولة وامتداد كل منها — `BRAND_LOGO_MIME_EXT`.
const Map<String, String> brandLogoMimeExt = {
  'image/jpeg': 'jpg',
  'image/png': 'png',
  'image/webp': 'webp',
};

/// الرابط العام لشعار محفوظ — نظير `getPublicUrl` في الويب (bucket
/// عام القراءة). null عند غياب المسار أو عنوان الخدمة.
String? brandLogoPublicUrl(String baseUrl, String? path) {
  if (path == null || path.isEmpty || baseUrl.isEmpty) return null;
  return '$baseUrl/storage/v1/object/public/$brandBucket/$path';
}

/// مفاتيح خط الطباعة — `PRINT_FONT_KEYS` في `lib/printFonts.ts`.
const List<String> printFontKeys = [
  'plex',
  'cairo',
  'tajawal',
  'almarai',
  'amiri',
];

bool isPrintFontKey(Object? value) =>
    value is String && printFontKeys.contains(value);

/// اسم عائلة الخط لمفتاح محفوظ — `printFontFamily` في
/// `lib/printFonts.ts` حرفيًا (الافتراضي/الغائب/الشاذ = Plex).
/// حدّ موثّق: حزمة الموبايل تحمل خط Plex وحده مضمّنًا؛ بقية
/// المفاتيح تُمرَّر باسم عائلتها أولًا (تعمل فور تضمين ملفها)
/// وتسقط عمليًا إلى Plex عبر `fontFamilyFallback` — لا كسر.
String printFontFamily(String? key) => switch (key) {
      'cairo' => 'Cairo',
      'tajawal' => 'Tajawal',
      'almarai' => 'Almarai',
      'amiri' => 'Amiri',
      _ => 'IBM Plex Sans Arabic',
    };

/// عيّنات لون اللهجة — `ACCENT_PRESETS` في `lib/brand.ts` حرفيًا
/// (التسميات مفاتيح ARB `common_accent_*` القائمة).
const List<String> accentPresets = [
  '#4f46e5',
  '#7c3aed',
  '#1d4ed8',
  '#0f766e',
  '#15803d',
  '#b45309',
  '#be185d',
  '#dc2626',
];

/// وقت ملخص صالح؟ 'HH:MM' (24 ساعة) — `isValidDigestTime` حرفيًا.
bool isValidDigestTime(Object? value) =>
    value is String && RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(value);

/// لهجة صالحة؟ `#RRGGBB` — `isValidAccent` في `lib/brand.ts` حرفيًا.
bool isValidAccent(Object? value) =>
    value is String && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value);

/// تحقق دخل الحفظ بنفس ترتيب `updateTeacherSettings` في الويب —
/// يرجع مفتاح ARB لأول قاعدة فاشلة، أو null عند الصلاحية.
/// (كل المفاتيح موجودة في ARB — وتُترجم عبر `localizeAppError`.)
String? validateTeacherSettingsInput(
  TeacherSettingsInput input,
  String teacherId,
) {
  if (input.whatsappTemplate.isEmpty) {
    return 'settings_settings_api_wa_template_empty';
  }
  if (input.centerSharePercent.isNaN ||
      input.centerSharePercent.isInfinite ||
      input.centerSharePercent < 0 ||
      input.centerSharePercent > 100) {
    return 'settings_settings_api_centre_share_range';
  }
  if (!reminderValues.contains(input.reminderMinutes)) {
    return 'settings_settings_api_reminder_invalid';
  }
  if (input.brandName != null && input.brandName!.length > 80) {
    return 'settings_settings_api_brand_name_too_long';
  }
  if (input.brandAccent != null && !isValidAccent(input.brandAccent)) {
    return 'settings_settings_api_accent_invalid';
  }
  if (input.brandLogoPath != null &&
      !input.brandLogoPath!.startsWith('$teacherId/')) {
    return 'settings_settings_api_logo_path_invalid';
  }
  if (input.pushDailyDigestTime != null &&
      !isValidDigestTime(input.pushDailyDigestTime)) {
    return 'settings_settings_api_digest_time_invalid';
  }
  if (input.printFont != null && !isPrintFontKey(input.printFont)) {
    return 'settings_settings_api_print_font_invalid';
  }
  return null;
}

// ---------------------------------------------------------------------------
// إعدادات دخول البوابات — `PortalAccessSettings` في
// `portal/accounts.ts` حرفيًا (أعمدة 0037 من نفس صف الإعدادات).
// ---------------------------------------------------------------------------

/// أقسام بوابة ولي الأمر — `GUARDIAN_SECTION_KEYS` في
/// `portal/tokenLifecycle.ts`.
enum GuardianSection { attendance, scores, notes, money, groups }

/// أقسام بوابة الطالب — `STUDENT_SECTION_KEYS` في
/// `portal/tokenLifecycle.ts`.
enum StudentSection { schedule, homework, grades, money, content }

/// مدد رابط مقترحة — `TTL_PRESET_DAYS` في `portal/tokenLifecycle.ts`.
const List<int> ttlPresetDays = [7, 30, 90, 180, 365];

/// مدة الرابط الافتراضية — `TOKEN_TTL_DAYS` (30 يومًا).
const int defaultTtlDays = 30;

/// ضبط مدة رابط لعدد صحيح بين 1 و365 يومًا — `clampTtlDays`
/// حرفيًا؛ القيم الفاسدة تسقط للافتراضي 30 بدل كسر توليد الرابط.
int clampTtlDays(int? value) {
  if (value == null) return defaultTtlDays;
  return value.clamp(1, 365);
}

class PortalAccessSettings {
  const PortalAccessSettings({
    required this.ttlDays,
    required this.guardian,
    required this.student,
  });

  /// من صف الإعدادات — `accessSettingsFromRow` حرفيًا:
  /// الغائب = ظاهر/30.
  factory PortalAccessSettings.fromSettings(TeacherSettings settings) =>
      PortalAccessSettings(
        ttlDays: settings.portalLinkTtlDays,
        guardian: {
          GuardianSection.attendance:
              settings.portalGuardianShowAttendance,
          GuardianSection.scores: settings.portalGuardianShowScores,
          GuardianSection.notes: settings.portalGuardianShowNotes,
          GuardianSection.money: settings.portalGuardianShowMoney,
          GuardianSection.groups: settings.portalGuardianShowGroups,
        },
        student: {
          StudentSection.schedule: settings.portalStudentShowSchedule,
          StudentSection.homework: settings.portalStudentShowHomework,
          StudentSection.grades: settings.portalStudentShowGrades,
          StudentSection.money: settings.portalStudentShowMoney,
          StudentSection.content: settings.portalStudentShowContent,
        },
      );

  final int ttlDays;
  final Map<GuardianSection, bool> guardian;
  final Map<StudentSection, bool> student;

  PortalAccessSettings copyWith({
    int? ttlDays,
    Map<GuardianSection, bool>? guardian,
    Map<StudentSection, bool>? student,
  }) =>
      PortalAccessSettings(
        ttlDays: ttlDays ?? this.ttlDays,
        guardian: guardian ?? this.guardian,
        student: student ?? this.student,
      );
}

// ---------------------------------------------------------------------------
// تقرير حذف الحساب — `DeleteAccountReport` في
// `settings/deleteAccount.ts` حرفيًا (حذف ناعم — مهاجرة 0075).
// ---------------------------------------------------------------------------

class DeleteAccountReport {
  const DeleteAccountReport({
    required this.teacherId,
    required this.softDeleted,
    required this.deletedAt,
    required this.purgeAfter,
    required this.centresMarked,
  });

  /// تحقق صارم من شكل التقرير المُرجع من RPC — `parseDeleteReport`
  /// حرفيًا: أي شكل شاذ = null (لم يُحذف شيء).
  static DeleteAccountReport? tryParse(Object? data) {
    if (data is! Map<String, dynamic>) return null;
    final teacherId = data['teacher_id'];
    final softDeleted = data['soft_deleted'];
    final deletedAt = data['deleted_at'];
    final purgeAfter = data['purge_after'];
    final centresMarked = data['centres_marked'];
    if (teacherId is! String || teacherId.isEmpty) return null;
    if (softDeleted != true) return null;
    if (deletedAt is! String || deletedAt.isEmpty) return null;
    if (purgeAfter is! String || purgeAfter.isEmpty) return null;
    if (centresMarked is! num) return null;
    return DeleteAccountReport(
      teacherId: teacherId,
      softDeleted: true,
      deletedAt: DateTime.parse(deletedAt),
      purgeAfter: DateTime.parse(purgeAfter),
      centresMarked: centresMarked.toInt(),
    );
  }

  final String teacherId;

  /// دائمًا true — الحذف ناعم (تعليم `deleted_at`) لا فعلي.
  final bool softDeleted;
  final DateTime deletedAt;

  /// نهاية نافذة السماح 30 يومًا قبل أي تصفية نهائية.
  final DateTime purgeAfter;

  /// عدد السناتر التي عُلّمت محذوفة.
  final int centresMarked;
}
