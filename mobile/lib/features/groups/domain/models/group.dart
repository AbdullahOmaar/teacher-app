import 'package:mister/features/groups/domain/group_slots.dart';

/// موديلات المجموعة — عقود F1-T1 v1.1 (§2-4). منقولة حرفيًا من types/database.ts.
enum BillingType {
  monthlyFixed,
  perSessionPrepaid,
  perSessionAttended,
  weeklyPackage
}

class Group {
  const Group({
    required this.id,
    required this.teacherId,
    required this.name,
    required this.billingType,
    required this.price,
    required this.days,
    required this.startTime,
    required this.durationMinutes,
    this.room,
    this.capacity,
    this.assistantName,
    this.links = const [],
    this.archivedAt,
    List<GroupSlot>? slots,
    required this.createdAt,
    required this.updatedAt,
  }) : _slots = slots;

  factory Group.fromJson(Map<String, dynamic> json) => Group(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        name: json['name'] as String,
        billingType: BillingType.values
            .byName(_billingFromDb(json['billing_type'] as String)),
        price: (json['price'] as num).toDouble(),
        days: (json['days'] as List).cast<int>(),
        startTime: json['start_time'] as String,
        durationMinutes: json['duration_minutes'] as int,
        room: json['room'] as String?,
        capacity: json['capacity'] as int?,
        assistantName: json['assistant_name'] as String?,
        links: (json['links'] as List?)?.cast<String>() ?? const [],
        slots: parseGroupSlots(
          json['slots'],
          days: (json['days'] as List).cast<int>(),
          startTime: json['start_time'] as String,
          durationMinutes: json['duration_minutes'] as int,
        ),
        archivedAt: json['archived_at'] == null
            ? null
            : DateTime.parse(json['archived_at'] as String),
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );

  final String id;
  final String teacherId;
  final String name;
  final BillingType billingType;
  final double price;

  /// 0 = الأحد … 6 = السبت (مطابق Date.getDay).
  final List<int> days;

  /// "HH:MM:SS" من Postgres.
  final String startTime;
  final int durationMinutes;
  final String? room;

  /// null = بلا حد.
  final int? capacity;
  final String? assistantName;
  final List<String> links;

  /// null = نشطة، وغير ذلك = مؤرشفة (لا حصص/تسجيل جديد).
  final DateTime? archivedAt;

  final List<GroupSlot>? _slots;

  /// المواعيد الأسبوعية — مصدر الحقيقة (3A-926): من عمود `slots`
  /// حين يوجد، وإلا مشتقة من المرايا القديمة (days/start/duration)
  /// كما `groupSlotsOf` في الويب.
  List<GroupSlot> get slots =>
      _slots ??
      slotsFromLegacy(
        days: days,
        startTime: startTime,
        durationMinutes: durationMinutes,
      );
  final DateTime createdAt;
  final DateTime updatedAt;

  static String _billingFromDb(String db) => switch (db) {
        'monthly_fixed' => 'monthlyFixed',
        'per_session_prepaid' => 'perSessionPrepaid',
        'per_session_attended' => 'perSessionAttended',
        'weekly_package' => 'weeklyPackage',
        _ => 'monthlyFixed',
      };

  static String billingToDb(BillingType type) => switch (type) {
        BillingType.monthlyFixed => 'monthly_fixed',
        BillingType.perSessionPrepaid => 'per_session_prepaid',
        BillingType.perSessionAttended => 'per_session_attended',
        BillingType.weeklyPackage => 'weekly_package',
      };
}

/// حقول إنشاء/تعديل مجموعة — عقود §3 (GroupInput).
class GroupInput {
  const GroupInput({
    required this.name,
    required this.billingType,
    required this.price,
    required this.days,
    required this.startTime,
    required this.durationMinutes,
    this.room,
    this.capacity,
    this.assistantName,
    this.links = const [],
    this.slots = const [],
  });

  final String name;
  final BillingType billingType;
  final double price;
  final List<int> days;
  final String startTime;
  final int durationMinutes;
  final String? room;
  final int? capacity;
  final String? assistantName;
  final List<String> links;

  /// المواعيد الأسبوعية الصريحة (3A-926) — فارغة = مسار قديم
  /// بالمرايا فقط (لا يُرسل عمود slots).
  final List<GroupSlot> slots;

  /// حمولة الحفظ — مرآة `groupPayload` في الويب: النصوص الحرة
  /// منظفة (`cleanText`)، والمواعيد كائنات JSON صريحة، والمرايا
  /// مشتقة من المواعيد نفسها حين توجد. [includeSlots] false عند
  /// إعادة المحاولة على قاعدة بلا مهاجرة 0070.
  Map<String, dynamic> toJson(String teacherId, {bool includeSlots = true}) {
    final mirrors = slots.isEmpty ? null : slotsToMirrors(slots);
    return {
      'teacher_id': teacherId,
      'name': cleanText(name),
      'billing_type': Group.billingToDb(billingType),
      'price': price,
      'days': mirrors?.days ?? days,
      'start_time': mirrors?.startTime ?? startTime,
      'duration_minutes': mirrors?.durationMinutes ?? durationMinutes,
      if (includeSlots && slots.isNotEmpty)
        'slots': [for (final s in slots) s.toJson()],
      'room': room == null ? null : cleanText(room!),
      'capacity': capacity,
      'assistant_name':
          assistantName == null ? null : cleanText(assistantName!),
      'links': links,
    };
  }
}

class GroupWaitlist {
  const GroupWaitlist({
    required this.id,
    required this.teacherId,
    required this.groupId,
    required this.name,
    this.phone,
    this.note,
    required this.source,
    this.wantsTrial = false,
    required this.createdAt,
  });

  factory GroupWaitlist.fromJson(Map<String, dynamic> json) => GroupWaitlist(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        groupId: json['group_id'] as String,
        name: json['name'] as String,
        phone: json['phone'] as String?,
        note: json['note'] as String?,
        // غياب source = الافتراضي الخادمي 'manual' (عقود v1.2).
        source: json['source'] as String? ?? 'manual',
        wantsTrial: json['wants_trial'] as bool? ?? false,
        createdAt: DateTime.parse(json['created_at'] as String),
      );

  final String id;
  final String teacherId;
  final String groupId;
  final String name;
  final String? phone;
  final String? note;

  /// 'manual' | 'booking_page'.
  final String source;
  final bool wantsTrial;
  final DateTime createdAt;
}

/// صف roster من fetchGroupRoster — عقود v1.2 (join enrollments × students).
class GroupMember {
  const GroupMember({
    required this.enrollmentId,
    required this.studentId,
    required this.groupId,
    required this.studentName,
    required this.studentCode,
    required this.studentPaused,
    this.priceOverride,
    this.prepaidSessions,
    required this.createdAt,
  });

  factory GroupMember.fromJson(Map<String, dynamic> json) {
    final student = (json['students'] as Map).cast<String, dynamic>();
    return GroupMember(
      enrollmentId: json['id'] as String,
      studentId: json['student_id'] as String,
      groupId: json['group_id'] as String,
      studentName: student['name'] as String? ?? '—',
      studentCode: student['public_code'] as String? ?? '',
      studentPaused: student['paused'] as bool? ?? false,
      priceOverride: (json['price_override'] as num?)?.toDouble(),
      prepaidSessions: json['prepaid_sessions'] as int?,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  final String enrollmentId;
  final String studentId;
  final String groupId;
  final String studentName;
  final String studentCode;
  final bool studentPaused;
  final double? priceOverride;
  final int? prepaidSessions;
  final DateTime createdAt;
}

/// دخل إضافة انتظار — عقود v1.2 (addWaitlistEntry في الويب).
/// source = 'manual' افتراضيًا خادميًا — لا يُرسل من العميل.
class WaitlistInput {
  const WaitlistInput({required this.name, this.phone, this.note});

  final String name;
  final String? phone;
  final String? note;

  Map<String, dynamic> toJson() => {
        'name': name,
        'phone': phone,
        'note': note,
      };
}

/// بصمة المجموعة — مرآة `GroupFootprint` في الويب: ما يرتبط بها
/// فعليًا، وأساس قرار «حذف نهائي أم أرشفة فقط». الحذف مسموح فقط
/// لمجموعة بلا أي تاريخ تشغيلي أو مالي (الانتظار وحده لا يمنع —
/// يُحذف cascade ويُذكر في التأكيد).
class GroupFootprint {
  const GroupFootprint({
    required this.enrollmentCount,
    required this.sessionCount,
    required this.invoiceCount,
    required this.assessmentCount,
    required this.waitlistCount,
  });

  final int enrollmentCount;
  final int sessionCount;
  final int invoiceCount;
  final int assessmentCount;
  final int waitlistCount;

  bool get canDelete =>
      enrollmentCount == 0 &&
      sessionCount == 0 &&
      invoiceCount == 0 &&
      assessmentCount == 0;
}
