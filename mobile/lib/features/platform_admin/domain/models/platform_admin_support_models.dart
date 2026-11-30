import 'package:mister/features/platform_admin/domain/models/platform_admin_core_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';

/// نماذج أدمن المنصة: إعلانات/تذاكر/أجهزة — عقود §9-4 v3.9.
/// المحلّلات مرآة الويب حرفيًا (`platform-admin/announcements.ts` /
/// `devices.ts`).

/// إعلان واحد كما يرجع من platform_announcements_list().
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

  /// تحويل إعلان خام — أي قيمة غائبة/مشوّهة تسقط إلى قيمة آمنة؛
  /// صف بلا id يُسقط من القائمة (null).
  static PlatformAnnouncement? tryParse(Object? data) {
    if (data is! Map) return null;
    final id = data['id'];
    if (id is! String || id.isEmpty) return null;
    return PlatformAnnouncement(
      id: id,
      title: asStringOrEmpty(data['title']),
      body: asStringOrEmpty(data['body']),
      kind: AnnouncementKind.fromWire(data['kind']),
      scheduledAt: asText(data['scheduled_at']),
      publishedAt: asStringOrEmpty(data['published_at']),
      createdAt: asStringOrEmpty(data['created_at']),
    );
  }

  /// تحويل قائمة إعلانات خام — غير المصفوفة ⇒ فارغة.
  static List<PlatformAnnouncement> parseList(Object? data) {
    if (data is! List) return const [];
    final out = <PlatformAnnouncement>[];
    for (final item in data) {
      final parsed = PlatformAnnouncement.tryParse(item);
      if (parsed != null) out.add(parsed);
    }
    return out;
  }

  final String id;
  final String title;
  final String body;
  final AnnouncementKind kind;
  final String? scheduledAt;
  final String publishedAt;
  final String createdAt;
}

/// تذكرة في قائمة الأدمن كما ترجع من platform_support_tickets().
class AdminTicketRow {
  const AdminTicketRow({
    required this.id,
    required this.teacherId,
    required this.teacherName,
    required this.subject,
    required this.status,
    required this.messageCount,
    required this.lastMessageAt,
    required this.createdAt,
    required this.updatedAt,
  });

  /// تحويل تذكرة خام — null عند غياب id.
  static AdminTicketRow? tryParse(Object? data) {
    if (data is! Map) return null;
    final id = data['id'];
    if (id is! String || id.isEmpty) return null;
    return AdminTicketRow(
      id: id,
      teacherId: asStringOrEmpty(data['teacher_id']),
      teacherName: asText(data['teacher_name']),
      subject: asStringOrEmpty(data['subject']),
      status: TicketStatus.fromWire(data['status']),
      messageCount: asCount(data['message_count']),
      lastMessageAt: asText(data['last_message_at']),
      createdAt: asStringOrEmpty(data['created_at']),
      updatedAt: asStringOrEmpty(data['updated_at']),
    );
  }

  /// تحويل قائمة تذاكر خام — غير المصفوفة ⇒ فارغة.
  static List<AdminTicketRow> parseList(Object? data) {
    if (data is! List) return const [];
    final out = <AdminTicketRow>[];
    for (final item in data) {
      final parsed = AdminTicketRow.tryParse(item);
      if (parsed != null) out.add(parsed);
    }
    return out;
  }

  final String id;
  final String teacherId;
  final String? teacherName;
  final String subject;
  final TicketStatus status;
  final int messageCount;
  final String? lastMessageAt;
  final String createdAt;
  final String updatedAt;
}

/// جهاز أدمن كما يرجع من list_platform_devices().
class AdminDevice {
  const AdminDevice({
    required this.id,
    required this.deviceHash,
    required this.label,
    required this.trusted,
    required this.firstSeenAt,
    required this.lastSeenAt,
  });

  /// تحويل حمولة list_platform_devices الخام — أي صف مشوّه يسقط.
  static List<AdminDevice> parseList(Object? data) {
    if (data is! List) return const [];
    final out = <AdminDevice>[];
    for (final item in data) {
      if (item is! Map) continue;
      final id = item['id'];
      final deviceHash = item['device_hash'];
      final label = item['label'];
      final trusted = item['trusted'];
      final firstSeenAt = item['first_seen_at'];
      final lastSeenAt = item['last_seen_at'];
      if (id is! String ||
          deviceHash is! String ||
          label is! String ||
          trusted is! bool ||
          firstSeenAt is! String ||
          lastSeenAt is! String) {
        continue;
      }
      out.add(
        AdminDevice(
          id: id,
          deviceHash: deviceHash,
          label: label,
          trusted: trusted,
          firstSeenAt: firstSeenAt,
          lastSeenAt: lastSeenAt,
        ),
      );
    }
    return out;
  }

  final String id;
  final String deviceHash;
  final String label;
  final bool trusted;
  final String firstSeenAt;
  final String lastSeenAt;
}

/// نتيجة تسجيل الجهاز — isNew صحيح عند أول ظهور فقط.
class RegisterDeviceResult {
  const RegisterDeviceResult({required this.isNew, required this.deviceId});

  final bool isNew;
  final String deviceId;
}
