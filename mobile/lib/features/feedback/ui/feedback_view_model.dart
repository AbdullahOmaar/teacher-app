import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/data/teacher_repository.dart';
import 'package:mister/features/feedback/data/feedback_models.dart';
import 'package:mister/features/feedback/data/teacher_feedback_repository.dart';

class FeedbackState {
  const FeedbackState({
    this.status = const UiState.loading(),
    this.unreadCount = 0,
    this.isOwner = false,
    this.loaded = false,
    this.currentUserId,
    this.busyIds = const {},
    this.errorKey,
    this.submitting = false,
  });

  final UiState<List<TeacherFeedbackRow>> status;

  /// عدد غير المقروءة — لشارة صف الإعدادات (تُقرأ عبر
  /// `feedbackBadgeProvider` من الحالة نفسها).
  final int unreadCount;

  /// مالك السنتر فقط يرى القائمة (مرآة `isOwner` في الويب —
  /// `FeedbackSection` تخفي القائمة عن غير المالك).
  final bool isOwner;

  /// اكتمل فحص الملكية (قبلها لا تُعرض القائمة ولا الملاحظة).
  final bool loaded;

  /// معرّف المستخدم الحالي — لحلّ «أنت» مقابل «عضو بالفريق».
  final String? currentUserId;

  /// معرّفات العناصر المشغولة بأمر تغيير حالة (زر واحد لكل عنصر).
  final Set<String> busyIds;

  /// مفتاح ARB لخطأ آخر أمر (الـView تترجمه).
  final String? errorKey;

  /// إرسال ملاحظة جارٍ — زر الإرسال معطّل/محمّل أثناءه.
  final bool submitting;

  List<TeacherFeedbackRow> get items => switch (status) {
        UiData(value: final r) => r,
        _ => const [],
      };

  /// الكاتب هو المستخدم الحالي؟ («أنت» مقابل «عضو بالفريق» —
  /// مرآة `FeedbackSection.tsx`).
  bool isOwnRow(TeacherFeedbackRow row) =>
      row.authorUserId == currentUserId;

  FeedbackState copyWith({
    UiState<List<TeacherFeedbackRow>>? status,
    int? unreadCount,
    bool? isOwner,
    bool? loaded,
    String? currentUserId,
    Set<String>? busyIds,
    String? errorKey,
    bool clearErrorKey = false,
    bool? submitting,
  }) =>
      FeedbackState(
        status: status ?? this.status,
        unreadCount: unreadCount ?? this.unreadCount,
        isOwner: isOwner ?? this.isOwner,
        loaded: loaded ?? this.loaded,
        currentUserId: currentUserId ?? this.currentUserId,
        busyIds: busyIds ?? this.busyIds,
        errorKey: clearErrorKey ? null : (errorKey ?? this.errorKey),
        submitting: submitting ?? this.submitting,
      );
}

/// فيوموديل شاشة الملاحظات الواردة (F3-T9 — عقود v3.0 §9-6 +
/// بطاقة الإرسال بعقود v3.8 §9-6).
///
/// مرآة `FeedbackSection.tsx`: بطاقة إرسال (نوع + جسم ≤4000 +
/// توست النجاح) + القائمة الأحدث أولًا (100 صف) + عدّاد غير
/// المقروء + زرّا «تحديد كمقروءة» (لجديدة) و«إغلاق» (لغير
/// المغلقة)؛ نجاح الأمر ⇒ إعادة تحميل؛ فشل ⇒ توست
/// `feedback_status_error`. غير المالك يرى المقدمة + بطاقة
/// الإرسال + ملاحظة `feedback_list_owner_only` فقط (بلا قائمة
/// — القائمة للمالك فقط بفعل RLS في الويب).
class FeedbackViewModel extends Notifier<FeedbackState> {
  @override
  FeedbackState build() {
    Future.microtask(load);
    return const FeedbackState();
  }

  TeacherFeedbackRepository get _repo =>
      ref.read(teacherFeedbackRepositoryProvider);
  TeacherRepository get _teachers => ref.read(teacherRepositoryProvider);

  Future<String> _teacherId() => ref.read(currentTeacherIdProvider.future);

  Future<void> load({bool quiet = false}) async {
    if (!quiet) {
      state = state.copyWith(
        status: const UiState.loading(),
        clearErrorKey: true,
      );
    }
    try {
      final teacherId = await _teacherId();
      final workspace = await _teachers.currentWorkspace();
      final gateway = ref.read(authGatewayProvider);
      final uid = gateway.currentUserId;
      final isOwner = uid != null && workspace.ownerUserId == uid;
      state = state.copyWith(
        isOwner: isOwner,
        currentUserId: uid,
        loaded: true,
      );
      if (!isOwner) {
        // غير المالك: بلا قائمة (القائمة للمالك فقط) — الواجهة
        // تعرض المقدمة + الملاحظة فقط.
        state = state.copyWith(status: const UiState.data([]));
        return;
      }
      final results = await Future.wait([
        _repo.list(teacherId),
        _repo.unreadCount(teacherId),
      ]);
      state = state.copyWith(
        status: UiState.data(results[0] as List<TeacherFeedbackRow>),
        unreadCount: results[1] as int,
      );
    } on AppError catch (e) {
      // التحديث الهادئ الفاشل (بعد إرسال ناجح) لا يمسّ القائمة
      // المعروضة — تتحدث في الزيارة التالية.
      if (quiet) return;
      state = state.copyWith(status: UiState.error(e), loaded: true);
    } catch (_) {
      if (quiet) return;
      state = state.copyWith(
        status: UiState.error(AppError.unknown()),
        loaded: true,
      );
    }
  }

  /// تغيير حالة ملاحظة — ثم إعادة التحميل (نمط التقييمات).
  Future<void> setStatus(
    TeacherFeedbackRow row,
    FeedbackStatus status,
  ) async {
    if (state.busyIds.contains(row.id)) return;
    state = state.copyWith(
      busyIds: {...state.busyIds, row.id},
      clearErrorKey: true,
    );
    try {
      await _repo.setStatus(row.id, status);
      await load();
    } on AppError catch (e) {
      state = state.copyWith(errorKey: e.arbKey);
    } finally {
      state = state.copyWith(
        busyIds: state.busyIds.where((id) => id != row.id).toSet(),
      );
    }
  }

  /// إرسال ملاحظة جديدة (عقود v3.8 §9-6 — مرآة `onSend` في
  /// `FeedbackSection.tsx`): يرجع `true` عند النجاح (الـView
  /// تمسح الحقل وتُظهر توست `feedback_sent_toast`)، و`false`
  /// عند الفشل (الـView تُظهر `errorKey`).
  ///
  /// الجسم يُفترض مقصوصًا وغير فارغ (التحقق في الـView قبل
  /// النداء — كما في الويب). النجاح ⇒ تحديث هادئ للقائمة
  /// للمالك (مرآة إبطال استعلامات الويب — الملاحظة الجديدة
  /// تظهر في القائمة + العدّاد يتحدث)؛ المساعد بلا قائمة أصلًا.
  Future<bool> submit(FeedbackKind kind, String body) async {
    if (state.submitting) return false;
    state = state.copyWith(submitting: true, clearErrorKey: true);
    try {
      final teacherId = await _teacherId();
      await _repo.submit(teacherId, kind, body);
      state = state.copyWith(submitting: false);
      if (state.isOwner) await load(quiet: true);
      return true;
    } on AppError catch (e) {
      state = state.copyWith(submitting: false, errorKey: e.arbKey);
      return false;
    } catch (_) {
      state = state.copyWith(
        submitting: false,
        errorKey: 'feedback_send_error',
      );
      return false;
    }
  }
}

final feedbackViewModelProvider =
    NotifierProvider<FeedbackViewModel, FeedbackState>(
  FeedbackViewModel.new,
);
