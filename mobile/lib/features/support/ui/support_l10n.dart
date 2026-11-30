// حلّ تسميات الدعم للترجمة — مرآة `announcementKindLabel` /
// `ticketStatusLabel` في الويب (تقرأ مفاتيح `support.*` حرفيًا).
// الدوال النقية في `support.dart` تعيد اسم المفتاح؛ وهنا يُحلّ
// الاسم لنص الترجمة من `AppLocalizations`.
import 'package:mister/features/support/domain/models/support.dart';
import 'package:mister/l10n/app_localizations.dart';

String announcementKindLabel(AppLocalizations l10n, AnnouncementKind kind) =>
    switch (kind) {
      AnnouncementKind.update => l10n.support_announcement_kind_update,
      AnnouncementKind.maintenance =>
        l10n.support_announcement_kind_maintenance,
      AnnouncementKind.general => l10n.support_announcement_kind_general,
    };

String ticketStatusLabel(AppLocalizations l10n, TicketStatus status) =>
    switch (status) {
      TicketStatus.newTicket => l10n.support_ticket_status_new,
      TicketStatus.inProgress => l10n.support_ticket_status_in_progress,
      TicketStatus.waitingTeacher =>
        l10n.support_ticket_status_waiting_teacher,
      TicketStatus.closed => l10n.support_ticket_status_closed,
    };
