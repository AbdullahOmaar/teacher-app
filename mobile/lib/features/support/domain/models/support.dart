// نماذج الدعم + إعلانات المنصة — عقود v3.0 §9-5.
// مرآة `features/support/api.ts` حرفيًا: الأنواع + المحلّلات +
// آلة الحالات (`statusAfterReply`) + تسميات الأنواع/الحالات.
// النصوص نفسها في ARB (`support_*`) — الدوال النقية هنا تعيد
// اسم مفتاح ARB فقط، والحلّ للترجمة في `support_l10n.dart`.

/// نوع الإعلان — مرآة `AnnouncementKind` في الويب.
enum AnnouncementKind { update, maintenance, general }

/// حالة التذكرة — مرآة `TicketStatus` في الويب.
/// (`new` كلمة محجوزة في Dart — القيمة هنا `newTicket` وقيمتها
/// السلكية `'new'`.)
enum TicketStatus { newTicket, inProgress, waitingTeacher, closed }

/// كاتب رسالة في خيط تذكرة — مرآة `authorKind` في الويب.
enum TicketAuthorKind { teacher, admin }

AnnouncementKind announcementKindFromRaw(Object? value) {
  return value == 'update'
      ? AnnouncementKind.update
      : value == 'maintenance'
          ? AnnouncementKind.maintenance
          : AnnouncementKind.general;
}

TicketStatus ticketStatusFromRaw(Object? value) {
  return value == 'in_progress'
      ? TicketStatus.inProgress
      : value == 'waiting_teacher'
          ? TicketStatus.waitingTeacher
          : value == 'closed'
              ? TicketStatus.closed
              : TicketStatus.newTicket;
}

TicketAuthorKind ticketAuthorKindFromRaw(Object? value) {
  return value == 'admin' ? TicketAuthorKind.admin : TicketAuthorKind.teacher;
}

String _asText(Object? value) => value is String ? value : '';

String? _asNullableText(Object? value) =>
    value is String ? value : null;

int _asCount(Object? value) {
  if (value is num && value.isFinite && value > 0) return value.floor();
  return 0;
}

/// إعلان منصة — مرآة `PlatformAnnouncement` في الويب.
class PlatformAnnouncement {
  const PlatformAnnouncement({
    required this.id,
    required this.title,
    required this.body,
    required this.kind,
    required this.scheduledAt,
    required this.publishedAt,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String body;
  final AnnouncementKind kind;

  /// ISO — null إن لم يُجدول؛ الصيانة وحدها تعرضه.
  final String? scheduledAt;

  /// ISO — تاريخ النشر المعروض.
  final String publishedAt;

  /// ISO.
  final String createdAt;

  /// مرآة `parseAnnouncement` — صف بلا `id` غير فارغ ⇒ null.
  static PlatformAnnouncement? tryParse(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    if (id is! String || id.isEmpty) return null;
    return PlatformAnnouncement(
      id: id,
      title: _asText(row['title']),
      body: _asText(row['body']),
      kind: announcementKindFromRaw(row['kind']),
      scheduledAt: _asNullableText(row['scheduled_at']),
      publishedAt: _asText(row['published_at']),
      createdAt: _asText(row['created_at']),
    );
  }

  static List<PlatformAnnouncement> parseList(Object? data) {
    if (data is! List) return const [];
    final out = <PlatformAnnouncement>[];
    for (final row in data) {
      final parsed = tryParse(row);
      if (parsed != null) out.add(parsed);
    }
    return out;
  }
}

/// رسالة واحدة في خيط تذكرة — مرآة `TicketMessage` في الويب.
class TicketMessage {
  const TicketMessage({
    required this.id,
    required this.authorKind,
    required this.body,
    required this.createdAt,
  });

  final String id;
  final TicketAuthorKind authorKind;
  final String body;

  /// ISO.
  final String createdAt;

  static TicketMessage? tryParse(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    if (id is! String || id.isEmpty) return null;
    return TicketMessage(
      id: id,
      authorKind: ticketAuthorKindFromRaw(row['author_kind']),
      body: _asText(row['body']),
      createdAt: _asText(row['created_at']),
    );
  }
}

/// تذكرة دعم في القائمة — مرآة `SupportTicket` في الويب.
class SupportTicket {
  const SupportTicket({
    required this.id,
    required this.subject,
    required this.status,
    required this.messageCount,
    required this.lastMessageAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String subject;
  final TicketStatus status;
  final int messageCount;

  /// ISO — null إن لم يصل رد بعد.
  final String? lastMessageAt;

  /// ISO.
  final String createdAt;

  /// ISO.
  final String updatedAt;

  /// مرآة `parseSupportTicket` — صف بلا `id` غير فارغ ⇒ null.
  static SupportTicket? tryParse(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    if (id is! String || id.isEmpty) return null;
    return SupportTicket(
      id: id,
      subject: _asText(row['subject']),
      status: ticketStatusFromRaw(row['status']),
      messageCount: _asCount(row['message_count']),
      lastMessageAt: _asNullableText(row['last_message_at']),
      createdAt: _asText(row['created_at']),
      updatedAt: _asText(row['updated_at']),
    );
  }

  static List<SupportTicket> parseList(Object? data) {
    if (data is! List) return const [];
    final out = <SupportTicket>[];
    for (final row in data) {
      final parsed = tryParse(row);
      if (parsed != null) out.add(parsed);
    }
    return out;
  }
}

/// خيط تذكرة كامل برسائله — مرآة `SupportTicketThread` في الويب.
class SupportTicketThread {
  const SupportTicketThread({
    required this.id,
    required this.teacherId,
    required this.subject,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    required this.messages,
  });

  final String id;
  final String teacherId;
  final String subject;
  final TicketStatus status;

  /// ISO.
  final String createdAt;

  /// ISO.
  final String updatedAt;
  final List<TicketMessage> messages;

  /// مرآة `parseTicketThread` — بلا `id` غير فارغ ⇒ null.
  static SupportTicketThread? tryParse(Object? data) {
    if (data is! Map) return null;
    final id = data['id'];
    if (id is! String || id.isEmpty) return null;
    final rawMessages = data['messages'];
    final messages = <TicketMessage>[];
    if (rawMessages is List) {
      for (final m in rawMessages) {
        final parsed = TicketMessage.tryParse(m);
        if (parsed != null) messages.add(parsed);
      }
    }
    return SupportTicketThread(
      id: id,
      teacherId: _asText(data['teacher_id']),
      subject: _asText(data['subject']),
      status: ticketStatusFromRaw(data['status']),
      createdAt: _asText(data['created_at']),
      updatedAt: _asText(data['updated_at']),
      messages: messages,
    );
  }
}

/// مدخل فتح تذكرة — مرآة وسائط `submit_support_ticket` في الويب
/// (`p_teacher_id`/`p_subject`/`p_body`)؛ المعرّف يملؤه الفيوموديل
/// من `currentTeacherIdProvider` (الريبو لا يعرف المدرّس الحالي).
class SupportTicketInput {
  const SupportTicketInput({
    required this.teacherId,
    required this.subject,
    required this.body,
  });

  final String teacherId;
  final String subject;
  final String body;
}

/// نتيجة الرد على تذكرة — مرآة رد `reply_support_ticket` في الويب.
class TicketReplyResult {
  const TicketReplyResult({
    required this.status,
    required this.authorKind,
  });

  final TicketStatus status;
  final TicketAuthorKind authorKind;
}

/// الحالة بعد ردّ على تذكرة — دالة نقية مرآة `statusAfterReply`
/// في الويب (ومرآة آلة الحالات الخادمية في `reply_support_ticket`):
/// رد الأدمن → `waiting_teacher`، رد المدرس → `in_progress`؛
/// المغلقة لا تقبل ردًا ⇒ null.
TicketStatus? statusAfterReply(
  TicketAuthorKind authorKind,
  TicketStatus currentStatus,
) {
  if (currentStatus == TicketStatus.closed) return null;
  return authorKind == TicketAuthorKind.admin
      ? TicketStatus.waitingTeacher
      : TicketStatus.inProgress;
}

/// اسم مفتاح ARB لتسمية نوع الإعلان — مرآة `announcementKindLabel`
/// في الويب (المفاتيح `support.announcementKind*` حرفيًا).
String announcementKindArbKey(AnnouncementKind kind) => switch (kind) {
      AnnouncementKind.update => 'support_announcement_kind_update',
      AnnouncementKind.maintenance =>
        'support_announcement_kind_maintenance',
      AnnouncementKind.general => 'support_announcement_kind_general',
    };

/// اسم مفتاح ARB لتسمية حالة التذكرة — مرآة `ticketStatusLabel`
/// في الويب (المفاتيح `support.ticketStatus*` حرفيًا).
String ticketStatusArbKey(TicketStatus status) => switch (status) {
      TicketStatus.newTicket => 'support_ticket_status_new',
      TicketStatus.inProgress => 'support_ticket_status_in_progress',
      TicketStatus.waitingTeacher => 'support_ticket_status_waiting_teacher',
      TicketStatus.closed => 'support_ticket_status_closed',
    };
