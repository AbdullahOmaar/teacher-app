// موديلات سجل النشاط — عقود فيز 2 v2.2 (§8-2). منقولة حرفيًا من
// `src/features/activity/api.ts` و`src/types/database.ts` في الويب
// (LOG_COLS — جدول activity_log، migration ‏0009).

/// دور الفاعل — قيد CHECK في المخطط (ActivityActorRole).
enum ActivityActorRole {
  owner,
  assistant;

  static ActivityActorRole fromDb(String db) =>
      db == 'assistant' ? ActivityActorRole.assistant : ActivityActorRole.owner;

  String get dbValue => name;
}

/// أنواع أحداث السجل — قائمة قيد CHECK في المخطط حرفيًا
/// (ActivityEventType في الويب — 22 قيمة، invoice_voided من 0086).
enum ActivityEventType {
  paymentCreated('payment_created'),
  paymentVoided('payment_voided'),
  invoiceCreated('invoice_created'),
  invoiceVoided('invoice_voided'),
  invoicesGenerated('invoices_generated'),
  attendanceSaved('attendance_saved'),
  memberInvited('member_invited'),
  memberJoined('member_joined'),
  memberRemoved('member_removed'),
  memberInviteCancelled('member_invite_cancelled'),
  memberPermissionsUpdated('member_permissions_updated'),
  memberSuspended('member_suspended'),
  memberReactivated('member_reactivated'),
  proofApproved('proof_approved'),
  proofRejected('proof_rejected'),
  studentDeleted('student_deleted'),
  studentArchived('student_archived'),
  studentUnarchived('student_unarchived'),
  groupDeleted('group_deleted'),
  groupArchived('group_archived'),
  groupUnarchived('group_unarchived'),
  cashboxClosed('cashbox_closed');

  const ActivityEventType(this.dbValue);

  final String dbValue;

  static ActivityEventType? fromDb(String db) {
    for (final v in ActivityEventType.values) {
      if (v.dbValue == db) return v;
    }
    return null;
  }
}

/// فلاتر قراءة السجل خادميًا — ActivityFilters في الويب حرفيًا
/// (fetchActivityLog — v2.2).
class ActivityFilters {
  const ActivityFilters({
    this.eventType,
    this.actorId,
    this.fromDate,
    this.toDate,
    this.search,
    this.limit = 200,
  });

  final ActivityEventType? eventType;
  final String? actorId;

  /// 'YYYY-MM-DD' شامل.
  final String? fromDate;

  /// 'YYYY-MM-DD' شامل.
  final String? toDate;
  final String? search;
  final int limit;
}

/// صف سجل نشاط — لقطة الفاعل والكيان وقت الحدث (تبقى بعد حذف الكيان).
class ActivityLogItem {
  const ActivityLogItem({
    required this.id,
    required this.teacherId,
    this.actorId,
    required this.actorRole,
    this.actorName,
    required this.eventType,
    this.entityType,
    this.entityId,
    this.entityLabel,
    this.details = const {},
    required this.createdAt,
  });

  factory ActivityLogItem.fromJson(Map<String, dynamic> json) =>
      ActivityLogItem(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        actorId: json['actor_id'] as String?,
        actorRole:
            ActivityActorRole.fromDb(json['actor_role'] as String? ?? 'owner'),
        actorName: json['actor_name'] as String?,
        eventType: json['event_type'] as String,
        entityType: json['entity_type'] as String?,
        entityId: json['entity_id'] as String?,
        entityLabel: json['entity_label'] as String?,
        details: (json['details'] as Map?)?.cast<String, dynamic>() ?? const {},
        createdAt: DateTime.parse(json['created_at'] as String),
      );

  final String id;
  final String teacherId;
  final String? actorId;
  final ActivityActorRole actorRole;

  /// اسم الفاعل وقت الحدث (لقطة) — null عند غيابه.
  final String? actorName;

  /// نوع الحدث كما في قاعدة البيانات — قيد CHECK في المخطط لقيم
  /// ActivityEventType في الويب (22 قيمة: payment_created …
  /// cashbox_closed). يُحفَظ نصًا خامًا كما يفعل الويب قبل التضييق،
  /// وتسميته العربية تُحلّ في طبقة العرض من مفاتيح `activity_event_*`.
  final String eventType;
  final String? entityType;
  final String? entityId;

  /// اسم الكيان وقت الحدث (لقطة).
  final String? entityLabel;

  /// تفاصيل حرة (jsonb) — مفاتيحها معروفة من كتّاب الأحداث في الويب.
  final Map<String, dynamic> details;
  final DateTime createdAt;
}

/// خيار فاعل لفلتر «مين عمل؟» — ActivityActorOption في الويب حرفيًا.
class ActivityActorOption {
  const ActivityActorOption({
    required this.id,
    required this.name,
    required this.role,
  });

  final String id;
  final String name;
  final ActivityActorRole role;
}
