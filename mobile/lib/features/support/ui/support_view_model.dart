// فيوموديل الدعم — عقود v3.0 §9-5.
//
// الحالة:
// - `tickets`: `UiData(null)` = «قريبًا» مصممة (0065 غير مطبّقة)؛
//   `UiData([])` = بلا تذاكر؛ خطأ ⇒ إعادة محاولة.
// - `openTicketId` + `thread`: خيط التذكرة المفتوحة (صفحة واحدة:
//   الرسائل والرد مدمجان في بطاقة التذكرة كما في الويب).
// - النماذج (حقول + تحقق العميل + حالات الإرسال) تملكها الشاشة
//   نفسها (نفس نمط نماذج الإعدادات)؛ الفيوموديل ينفّذ
//   الإرسال/الرد ويعيد تحميل البيانات، ويعيد الخطأ للمتصل
//   (الشاشة تحوّله لتوست).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/support/domain/models/support.dart';

class SupportTicketsState {
  const SupportTicketsState({
    this.tickets = const UiState.loading(),
    this.openTicketId,
    this.thread = const UiState.initial(),
  });

  final UiState<List<SupportTicket>?> tickets;
  final String? openTicketId;
  final UiState<SupportTicketThread?> thread;

  SupportTicketsState copyWith({
    UiState<List<SupportTicket>?>? tickets,
    String? openTicketId,
    bool closeTicket = false,
    UiState<SupportTicketThread?>? thread,
  }) {
    return SupportTicketsState(
      tickets: tickets ?? this.tickets,
      openTicketId: closeTicket ? null : (openTicketId ?? this.openTicketId),
      thread: thread ?? this.thread,
    );
  }
}

class SupportViewModel extends Notifier<SupportTicketsState> {
  @override
  SupportTicketsState build() {
    Future.microtask(load);
    return const SupportTicketsState();
  }

  Future<void> load() async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final tickets = await ref
          .read(supportRepositoryProvider)
          .myTickets(teacherId);
      state = state.copyWith(tickets: UiState.data(tickets));
    } on AppError catch (e) {
      state = state.copyWith(tickets: UiState.error(e));
    } catch (e) {
      state = state.copyWith(
        tickets: UiState.error(AppError.unknown()),
      );
    }
  }

  /// فتح/إغلاق خيط تذكرة — الإغلاق يمسح الخيط فورًا.
  Future<void> toggleTicket(String ticketId) async {
    if (state.openTicketId == ticketId) {
      state = state.copyWith(
        closeTicket: true,
        thread: const UiState.initial(),
      );
      return;
    }
    state = state.copyWith(
      openTicketId: ticketId,
      thread: const UiState.loading(),
    );
    try {
      final thread = await ref
          .read(supportRepositoryProvider)
          .ticketThread(ticketId);
      state = state.copyWith(thread: UiState.data(thread));
    } on AppError catch (e) {
      state = state.copyWith(thread: UiState.error(e));
    } catch (e) {
      state = state.copyWith(
        thread: UiState.error(AppError.unknown()),
      );
    }
  }

  /// إعادة تحميل خيط التذكرة المفتوحة حاليًا (زر «إعادة المحاولة»
  /// داخل البطاقة).
  Future<void> reloadThread() async {
    final openId = state.openTicketId;
    if (openId == null) return;
    state = state.copyWith(thread: const UiState.loading());
    try {
      final thread = await ref
          .read(supportRepositoryProvider)
          .ticketThread(openId);
      state = state.copyWith(thread: UiState.data(thread));
    } on AppError catch (e) {
      state = state.copyWith(thread: UiState.error(e));
    } catch (e) {
      state = state.copyWith(
        thread: UiState.error(AppError.unknown()),
      );
    }
  }

  /// إرسال تذكرة جديدة — يعيد id التذكرة؛ الخطأ ينتشر للمتصل.
  Future<String> submitTicket(String subject, String body) async {
    final teacherId = await ref.read(currentTeacherIdProvider.future);
    final id = await ref.read(supportRepositoryProvider).submitTicket(
          SupportTicketInput(
            teacherId: teacherId,
            subject: subject,
            body: body,
          ),
        );
    await load();
    return id;
  }

  /// الرد على تذكرة مفتوحة — يعيد تحميل الخيط من الخادم؛
  /// الخطأ ينتشر للمتصل.
  Future<void> replyToTicket(String ticketId, String body) async {
    await ref
        .read(supportRepositoryProvider)
        .replyToTicket(ticketId, body);
    final thread = await ref
        .read(supportRepositoryProvider)
        .ticketThread(ticketId);
    state = state.copyWith(thread: UiState.data(thread));
    await load();
  }
}

final supportViewModelProvider =
    NotifierProvider<SupportViewModel, SupportTicketsState>(
  SupportViewModel.new,
);
