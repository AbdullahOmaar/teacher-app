import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';

/// استخدام مساحة العمل في لوحة الأدمن — مرآة `usage.ts` في الويب
/// حرفيًا (0062/0094): نفس عقد `usage_summary` الذي يقرأه المدرس
/// عن نفسه، وحارس الدالة يشمل أدمن المنصة فلا دالة إدارية موازية.
/// قبل تطبيق المهاجرة ترجع الدالة null فتظهر حالة «قريبًا» المصممة
/// — لا أرقام مخترعة ولا خطأ خام.

/// استخدام مفتاح واحد: حد/مستخدم/متبقٍ — null في الحد = بلا حد.
class AdminUsageEntry {
  const AdminUsageEntry({
    required this.limit,
    required this.used,
    required this.remaining,
    required this.atLimit,
  });

  final int? limit;
  final int used;
  final int? remaining;
  final bool atLimit;
}

int _asNonNegativeInt(Object? value) {
  if (value is num && value.isFinite && value >= 0) return value.floor();
  return 0;
}

int? _asLimit(Object? value) {
  if (value == null) return null;
  if (value is num && value.isFinite && value >= 0) return value.floor();
  return null;
}

/// تحويل مدخل استخدام خام — أي قيمة مشوّهة تسقط إلى used=0
/// وlimit=null بدل كسر العرض؛ atLimit تُشتق لا تُؤخذ من الحمولة.
AdminUsageEntry parseAdminUsageEntry(Object? data) {
  if (data is! Map) {
    return const AdminUsageEntry(
      limit: null,
      used: 0,
      remaining: null,
      atLimit: false,
    );
  }
  final limit = _asLimit(data['limit']);
  final used = _asNonNegativeInt(data['used']);
  return AdminUsageEntry(
    limit: limit,
    used: used,
    remaining: limit == null ? null : (limit - used < 0 ? 0 : limit - used),
    atLimit: limit != null && used >= limit,
  );
}

/// ملخص استخدام مساحة عمل كما يرجع من `usage_summary()`.
class AdminUsageSummary {
  const AdminUsageSummary({
    required this.teacherId,
    required this.periodMonth,
    required this.students,
    required this.messagesMonth,
    required this.storageMb,
    required this.teamMembers,
    required this.aiMessagesMonth,
  });

  final String teacherId;

  /// أول يوم في شهر العدّ (ISO date) — فارغ عند غيابه في الحمولة.
  final String periodMonth;
  final AdminUsageEntry students;
  final AdminUsageEntry messagesMonth;
  final AdminUsageEntry storageMb;
  final AdminUsageEntry teamMembers;
  final AdminUsageEntry aiMessagesMonth;

  AdminUsageEntry entryFor(LimitKey key) => switch (key) {
        LimitKey.maxStudents => students,
        LimitKey.maxMessagesMonth => messagesMonth,
        LimitKey.maxStorageMb => storageMb,
        LimitKey.maxTeamMembers => teamMembers,
        LimitKey.maxAiMessagesMonth => aiMessagesMonth,
      };
}

/// تحويل حمولة `usage_summary` الخام — null عند غياب الصف أو
/// تشوّهه (فيُخفى العرض لحالة «قريبًا»)؛ المدخلات الغائبة تسقط
/// إلى بلا حد.
AdminUsageSummary? parseAdminUsageSummary(Object? data) {
  if (data is! Map) return null;
  final teacherId = data['teacher_id'];
  if (teacherId is! String || teacherId.isEmpty) return null;
  final period = data['period_month'];
  return AdminUsageSummary(
    teacherId: teacherId,
    periodMonth: period is String && period.isNotEmpty ? period : '',
    students: parseAdminUsageEntry(data['students']),
    messagesMonth: parseAdminUsageEntry(data['messages_month']),
    storageMb: parseAdminUsageEntry(data['storage_mb']),
    teamMembers: parseAdminUsageEntry(data['team_members']),
    aiMessagesMonth: parseAdminUsageEntry(data['ai_messages_month']),
  );
}

/// صف عرض استخدام واحد: مفتاح الحد + أرقامه المشتقة.
class AdminUsageRow {
  const AdminUsageRow({
    required this.key,
    required this.used,
    required this.limit,
    required this.remaining,
    required this.atLimit,
    required this.percentUsed,
  });

  final LimitKey key;
  final int used;
  final int? limit;
  final int? remaining;
  final bool atLimit;

  /// نسبة المستهلك من الحد (0..1) لشريط التقدم — null عند غياب
  /// الحد (بلا حد فلا شريط)؛ حدّ صفري = نسبة كاملة بالتعريف.
  final double? percentUsed;
}

/// تشكيل صفوف العرض الخمسة بترتيب مفاتيح الحدود الثابت — كل
/// الأرقام من الملخص نفسه؛ المشتق الوحيد نسبة الشريط مسقوفة عند 1.
List<AdminUsageRow> buildAdminUsageRows(AdminUsageSummary summary) {
  return [
    for (final key in LimitKey.values)
      () {
        final entry = summary.entryFor(key);
        return AdminUsageRow(
          key: key,
          used: entry.used,
          limit: entry.limit,
          remaining: entry.remaining,
          atLimit: entry.atLimit,
          percentUsed: entry.limit == null
              ? null
              : entry.limit == 0
                  ? 1
                  : (entry.used / entry.limit! > 1
                      ? 1
                      : entry.used / entry.limit!),
        );
      }(),
  ];
}

/// لا استهلاك مسجلاً في أي مفتاح — لسطر «لا استهلاك» المصمم.
bool isAdminUsageEmpty(AdminUsageSummary summary) =>
    buildAdminUsageRows(summary).every((row) => row.used == 0);
