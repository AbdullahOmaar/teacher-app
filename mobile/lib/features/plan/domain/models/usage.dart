/// إدخال استخدام واحد — عقود §9-10 (0062).
/// `remaining`/`atLimit` مشتقان في العميل دائمًا ولا يُؤخذان
/// من الحمولة أبدًا (مرآة `parseUsageEntry` في الويب — الخادم
/// يرجعهما أيضًا لكن المحلّل يتجاهلهما).
class UsageEntry {
  const UsageEntry({
    required this.limit,
    required this.used,
    required this.remaining,
    required this.atLimit,
  });

  /// مشوّه ⇒ `{limit: null, used: 0, remaining: null, atLimit: false}`.
  factory UsageEntry.fromJson(Object? json) {
    final map = json is Map
        ? (json is Map<String, dynamic>
            ? json
            : json.cast<String, dynamic>())
        : null;
    final limit = map == null ? null : _asInt(map['limit']);
    final used = map == null ? 0 : (_asInt(map['used']) ?? 0);
    final remaining =
        limit == null ? null : (limit - used < 0 ? 0 : limit - used);
    return UsageEntry(
      limit: limit,
      used: used,
      remaining: remaining,
      atLimit: limit != null && used >= limit,
    );
  }

  /// الحد الفعّال — null = بلا حد.
  final int? limit;

  /// المستهلك هذا الشهر.
  final int used;

  /// المتبقي المشتق (`max(limit − used, 0)`) — null بلا حد.
  final int? remaining;

  /// عند الحد أو فوقه (`used >= limit`) — false بلا حد.
  final bool atLimit;
}

/// ملخص الاستخدام الشهري — عقود §9-10 (0062).
/// قراءة `usage_summary` (الحارس: مالك أو عضو نشط أو أدمن).
/// null = الصف مفقود/مشوّه؛ الإدخالات المفقودة ⇒ بلا حد.
class UsageSummary {
  const UsageSummary({
    required this.teacherId,
    required this.periodMonth,
    required this.students,
    required this.messagesMonth,
    required this.storageMb,
    required this.teamMembers,
    required this.aiMessagesMonth,
  });

  /// null = الحمولة مفقودة أو مشوّهة (بلا استثناء).
  static UsageSummary? tryParse(Object? json) {
    if (json is! Map) return null;
    final map = json is Map<String, dynamic>
        ? json
        : json.cast<String, dynamic>();
    final teacherId = map['teacher_id'];
    final periodMonth = _parseDate(map['period_month']);
    if (teacherId is! String || periodMonth == null) return null;
    return UsageSummary(
      teacherId: teacherId,
      periodMonth: periodMonth,
      students: UsageEntry.fromJson(map['students']),
      messagesMonth: UsageEntry.fromJson(map['messages_month']),
      storageMb: UsageEntry.fromJson(map['storage_mb']),
      teamMembers: UsageEntry.fromJson(map['team_members']),
      aiMessagesMonth: UsageEntry.fromJson(map['ai_messages_month']),
    );
  }

  final String teacherId;

  /// أول يوم من شهر العدّ (تاريخ ISO).
  final DateTime periodMonth;
  final UsageEntry students;
  final UsageEntry messagesMonth;
  final UsageEntry storageMb;
  final UsageEntry teamMembers;
  final UsageEntry aiMessagesMonth;
}

/// عدد صحيح من JSON — غير رقمي ⇒ null (لا رمي).
int? _asInt(Object? value) => value is num ? value.toInt() : null;

/// تاريخ ISO، أو null عند الغياب/التشوّه (لا رمي).
DateTime? _parseDate(Object? value) {
  if (value is! String || value.isEmpty) return null;
  return DateTime.tryParse(value);
}
