import 'package:mister/core/data/services.dart';
import 'package:mister/features/activity/domain/models/activity.dart';
import 'package:mister/features/auth/data/auth_gateway.dart';

/// حدث سجل واحد — مرآة `ActivityEventInput` في الويب
/// (`src/features/activity/api.ts`).
class ActivityEvent {
  const ActivityEvent({
    required this.type,
    this.entityType,
    this.entityId,
    this.entityLabel,
    this.details = const {},
  });

  /// نوع الحدث (قيد CHECK في المخطط — `ActivityEventType`).
  final ActivityEventType type;

  /// نوع الكيان (`teacher_member` لأحداث الفريق).
  final String? entityType;

  /// معرّف الكيان (معرّف صف العضو).
  final String? entityId;

  /// تسمية الكيان (البريد المدعو أو معرّف الحساب).
  final String? entityLabel;

  /// التفاصيل حرفيًا كما الويب (`invited_via` / `permissions` / …).
  final Map<String, Object?> details;
}

/// كاتب سجل النشاط — مرآة `logActivity` في الويب (عقود v3.6 §9-8).
///
/// العقدان الحاكمان من الويب حرفيًا:
/// 1) Fail-safe مطلق: لا يرمي أبدًا — أي فشل (لا جلسة، RLS، شبكة)
///    يُبتلع بصمت، فخطأ السجل لا يكسر الحفظ الأصلي إطلاقًا. لهذا
///    تُستدعى بصيغة نار-وانسى (`unawaited`) بعد نجاح الطفرة.
/// 2) الفاعل من الجلسة فقط: `actor_id`/الدور/الاسم يُحلّون من جلسة
///    Supabase الحالية وقت الحدث (لا معاملات من المستدعي)، وسياسات
///    RLS تفرض `actor_id = auth.uid()` قاعديًا. الدور: المالك إن
///    كان الفاعل هو `teacherId` نفسه، وإلا مساعد. الاسم لقطة:
///    `display_name` من `teachers` إن وُجد لصاحب الجلسة، وإلا بريده.
abstract class ActivityWriter {
  Future<void> logActivity(String teacherId, ActivityEvent event);
}

class ActivityWriterImpl implements ActivityWriter {
  ActivityWriterImpl(this._service, this._gateway);

  final SupabaseService _service;
  final AuthGateway _gateway;

  /// لقطة الفاعل لكل (مستخدم، نطاق) داخل الجلسة — مرآة `actorCache`
  /// في الويب (الاسم نادر التغير فلا يتكرر الاستعلام).
  final Map<String, _ActorSnapshot> _actorCache = {};

  @override
  Future<void> logActivity(String teacherId, ActivityEvent event) async {
    try {
      final uid = _gateway.currentUserId;
      if (uid == null || teacherId.isEmpty) return;
      final actor = await _resolveActor(teacherId, uid);
      await _service.insertRow('activity_log', {
        'teacher_id': teacherId,
        'actor_id': actor.id,
        'actor_role': actor.role.dbValue,
        'actor_name': actor.name,
        'event_type': event.type.dbValue,
        'entity_type': event.entityType,
        'entity_id': event.entityId,
        'entity_label': event.entityLabel,
        'details': event.details,
      });
    } catch (_) {
      // ابتلاع مقصود وموثّق (عقد fail-safe في الويب): السجل طبقة
      // تدقيق مساعدة، لا جزء من العملية — خطأه لا يكسر الحفظ الأصلي.
    }
  }

  Future<_ActorSnapshot> _resolveActor(String teacherId, String uid) async {
    final cacheKey = '$uid|$teacherId';
    final cached = _actorCache[cacheKey];
    if (cached != null) return cached;
    final role = uid == teacherId
        ? ActivityActorRole.owner
        : ActivityActorRole.assistant;
    String? name;
    try {
      final rows = await _service.select(
        'teachers',
        columns: 'display_name',
        filters: {'id': uid},
      );
      final display =
          rows.isEmpty ? null : rows.first['display_name'] as String?;
      if (display != null && display.isNotEmpty) name = display;
    } catch (_) {
      // الاسم التخميني (بريد الجلسة) يكفي — التسجيل لا يفشل لاسم.
    }
    name ??= _gateway.currentUserEmail;
    final snapshot = _ActorSnapshot(id: uid, role: role, name: name);
    _actorCache[cacheKey] = snapshot;
    return snapshot;
  }
}

class _ActorSnapshot {
  const _ActorSnapshot({
    required this.id,
    required this.role,
    required this.name,
  });

  final String id;
  final ActivityActorRole role;
  final String? name;
}
