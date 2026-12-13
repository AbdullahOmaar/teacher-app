// تنفيذ وهمي لريبو الدعم — لوضع تطوير الواجهة واختباراتها فقط.
//
// بيانات حتمية ثابتة (fixtures) مطابقة لأشكال العقود — تواريخ ISO
// ثابتة (2026-11) فلا تتعفّن اللقطات بانزياح التاريخ.
// `comingSoon: true` يحاكي غياب 0065 (القراءات ⇒ null)؛
// `empty: true` يحاكي قوائم فارغة؛ والافتراضي بيانات ممتلئة.
import 'package:mister/features/support/data/support_repository.dart';
import 'package:mister/features/support/domain/models/support.dart';

class FakeSupportRepository implements SupportRepository {
  FakeSupportRepository({
    this.comingSoon = false,
    this.empty = false,
    List<PlatformAnnouncement>? announcements,
    List<SupportTicket>? tickets,
    SupportTicketThread? thread,
  })  : announcementsFixture = announcements ??
            const [
              PlatformAnnouncement(
                id: 'ann-1',
                title: 'تحديث المنصة 2.0',
                body:
                    'أضفنا المساعد الذكي وإعلانات المنصة والدعم الفني من جوه التطبيق.',
                kind: AnnouncementKind.update,
                scheduledAt: null,
                publishedAt: '2026-11-20T10:00:00Z',
                createdAt: '2026-11-20T10:00:00Z',
              ),
              PlatformAnnouncement(
                id: 'ann-2',
                title: 'صيانة مجدولة',
                body: 'صيانة دورية للخوادم — قد يتوقف التطبيق دقائق معدودة.',
                kind: AnnouncementKind.maintenance,
                scheduledAt: '2026-11-28T02:00:00Z',
                publishedAt: '2026-11-25T10:00:00Z',
                createdAt: '2026-11-25T10:00:00Z',
              ),
            ],
        ticketsFixture = tickets ??
            const [
              SupportTicket(
                id: 't-1',
                subject: 'مشكلة في تسجيل الحضور',
                status: TicketStatus.waitingTeacher,
                messageCount: 2,
                lastMessageAt: '2026-11-26T14:30:00Z',
                createdAt: '2026-11-25T09:00:00Z',
                updatedAt: '2026-11-26T14:30:00Z',
              ),
              SupportTicket(
                id: 't-2',
                subject: 'سؤال عن الفواتير',
                status: TicketStatus.closed,
                messageCount: 3,
                lastMessageAt: '2026-11-24T11:00:00Z',
                createdAt: '2026-11-23T09:00:00Z',
                updatedAt: '2026-11-24T11:00:00Z',
              ),
            ],
        threadFixture = thread ??
            const SupportTicketThread(
              id: 't-1',
              teacherId: 'teacher-fixture',
              subject: 'مشكلة في تسجيل الحضور',
              status: TicketStatus.waitingTeacher,
              createdAt: '2026-11-25T09:00:00Z',
              updatedAt: '2026-11-26T14:30:00Z',
              messages: [
                TicketMessage(
                  id: 'm-1',
                  authorKind: TicketAuthorKind.teacher,
                  body: 'الحضور لا يُسجَّل في حصة المجموعة أ.',
                  createdAt: '2026-11-25T09:00:00Z',
                ),
                TicketMessage(
                  id: 'm-2',
                  authorKind: TicketAuthorKind.admin,
                  body:
                      'جرّب تحديث الصفحة وإعادة تسجيل الحضور، وأخبرنا بالنتيجة.',
                  createdAt: '2026-11-26T14:30:00Z',
                ),
              ],
            );

  final bool comingSoon;
  final bool empty;
  final List<PlatformAnnouncement> announcementsFixture;
  final List<SupportTicket> ticketsFixture;
  final SupportTicketThread threadFixture;

  /// التذاكر الحية — `submitTicket` يضيف إليها، و`replyToTicket`
  /// يضيف رسالة للخيط ويحدّث الحالة (مرآة آلة الحالات).
  late final List<SupportTicket> _tickets = List.of(ticketsFixture);
  late SupportTicketThread _thread = threadFixture;

  /// معرّفات الإعلانات المُقرّ بقراءتها (لفحص الاختبارات).
  final List<String> readAnnouncementIds = [];

  List<SupportTicket> get liveTickets => List.unmodifiable(_tickets);
  SupportTicketThread get liveThread => _thread;

  @override
  Future<List<PlatformAnnouncement>?> myAnnouncements() async {
    if (comingSoon) return null;
    if (empty) return const [];
    return List.unmodifiable(announcementsFixture);
  }

  @override
  Future<void> markAnnouncementsRead(List<String> announcementIds) async {
    readAnnouncementIds.addAll(announcementIds);
  }

  @override
  Future<String> submitTicket(SupportTicketInput input) async {
    final id = 't-new-${_tickets.length + 1}';
    _tickets.insert(
      0,
      SupportTicket(
        id: id,
        subject: input.subject,
        status: TicketStatus.newTicket,
        messageCount: 1,
        lastMessageAt: null,
        createdAt: '2026-11-28T18:30:00Z',
        updatedAt: '2026-11-28T18:30:00Z',
      ),
    );
    return id;
  }

  @override
  Future<List<SupportTicket>?> myTickets(String teacherId) async {
    if (comingSoon) return null;
    if (empty) return const [];
    return List.unmodifiable(_tickets);
  }

  @override
  Future<SupportTicketThread?> ticketThread(String ticketId) async {
    if (comingSoon) return null;
    return _thread.id == ticketId ? _thread : null;
  }

  @override
  Future<TicketReplyResult> replyToTicket(
    String ticketId,
    String body,
  ) async {
    final next = statusAfterReply(
      TicketAuthorKind.teacher,
      _thread.status,
    );
    if (next == null) {
      return const TicketReplyResult(
        status: TicketStatus.closed,
        authorKind: TicketAuthorKind.teacher,
      );
    }
    _thread = SupportTicketThread(
      id: _thread.id,
      teacherId: _thread.teacherId,
      subject: _thread.subject,
      status: next,
      createdAt: _thread.createdAt,
      updatedAt: '2026-11-28T18:30:00Z',
      messages: [
        ..._thread.messages,
        TicketMessage(
          id: 'm-reply-${_thread.messages.length + 1}',
          authorKind: TicketAuthorKind.teacher,
          body: body,
          createdAt: '2026-11-28T18:30:00Z',
        ),
      ],
    );
    return TicketReplyResult(
      status: next,
      authorKind: TicketAuthorKind.teacher,
    );
  }
}
