// التنفيذ الحقيقي لريبو الدعم — عقود v3.0 §9-5.
// الـRPCs فوق خدمة Supabase الوحيدة؛ غياب الدالة (0065 غير
// مطبّقة — PGRST202/42883 ⇒ `common_schema_missing`) ⇒ null
// للقراءات (مرآة `isMissingRpcFunction ⇒ null` في الويب) فتعرض
// الصفحات «قريبًا» مصممة؛ أي خطأ آخر ينتشر كما هو.
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/support/data/support_repository.dart';
import 'package:mister/features/support/domain/models/support.dart';

class SupportRepositoryImpl implements SupportRepository {
  SupportRepositoryImpl(this._service);

  final SupabaseService _service;

  /// غياب الـRPC ⇒ null؛ أي خطأ آخر يُعاد كما هو (بلا ابتلاع صامت).
  Future<T?> _rpcOrNull<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on AppError catch (e) {
      if (e.arbKey == 'common_schema_missing') return null;
      rethrow;
    }
  }

  @override
  Future<List<PlatformAnnouncement>?> myAnnouncements() async {
    final rows = await _rpcOrNull(
      () => _service.rpcList('platform_announcements_for_me', const {}),
    );
    if (rows == null) return null;
    return PlatformAnnouncement.parseList(rows);
  }

  @override
  Future<void> markAnnouncementsRead(List<String> announcementIds) async {
    // كل إعلان معروض يُقرّ باسم حساب المدرس — كسر تجربة القراءة
    // من أجل عدّاد قراءة مرفوض، فأي خطأ يُبتلع (مرآة الويب).
    for (final id in announcementIds) {
      try {
        await _service.rpc('mark_announcement_read', {
          'p_announcement_id': id,
        });
      } catch (_) {
        // best-effort — غياب 0118 لا يكسر القائمة.
      }
    }
  }

  @override
  Future<String> submitTicket(SupportTicketInput input) async {
    final row = await _service.rpc('submit_support_ticket', {
      'p_teacher_id': input.teacherId,
      'p_subject': input.subject,
      'p_body': input.body,
    });
    final id = row?['id'];
    return id is String ? id : '';
  }

  @override
  Future<List<SupportTicket>?> myTickets(String teacherId) async {
    final rows = await _rpcOrNull(
      () => _service.rpcList('my_support_tickets', {
        'p_teacher_id': teacherId,
      }),
    );
    if (rows == null) return null;
    return SupportTicket.parseList(rows);
  }

  @override
  Future<SupportTicketThread?> ticketThread(String ticketId) async {
    final row = await _rpcOrNull(
      () => _service.rpc('support_ticket_thread', {
        'p_ticket_id': ticketId,
      }),
    );
    if (row == null) return null;
    return SupportTicketThread.tryParse(row);
  }

  @override
  Future<TicketReplyResult> replyToTicket(
    String ticketId,
    String body,
  ) async {
    final row = await _service.rpc('reply_support_ticket', {
      'p_ticket_id': ticketId,
      'p_body': body,
    });
    return TicketReplyResult(
      status: ticketStatusFromRaw(row?['status']),
      authorKind: ticketAuthorKindFromRaw(row?['author_kind']),
    );
  }
}
