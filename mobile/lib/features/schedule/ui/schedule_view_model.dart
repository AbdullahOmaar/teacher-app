import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/schedule/domain/generation.dart';
import 'package:mister/features/schedule/domain/models/session.dart';

/// بيانات أسبوع الجدول — حصص + إجازات + أسماء مجموعات.
class ScheduleData {
  const ScheduleData({
    required this.weekStart,
    required this.sessions,
    required this.holidays,
    required this.groupNames,
  });

  /// الأحد أول الأسبوع (ترقيم الويب: 0 = الأحد).
  final DateTime weekStart;
  final List<Session> sessions;
  final List<Holiday> holidays;
  final Map<String, String> groupNames;

  List<Session> sessionsOn(DateTime day) {
    return sessions
        .where(
          (s) =>
              s.sessionDate.year == day.year &&
              s.sessionDate.month == day.month &&
              s.sessionDate.day == day.day,
        )
        .toList();
  }

  Holiday? holidayOn(DateTime day) {
    for (final h in holidays) {
      if (h.holidayDate.year == day.year &&
          h.holidayDate.month == day.month &&
          h.holidayDate.day == day.day) {
        return h;
      }
    }
    return null;
  }

  String groupName(String groupId) => groupNames[groupId] ?? '';
}

/// فيوموديل الجدول — أسبوع قابل للتنقل؛ التوليد RPC خادمي (0022)
/// يُضمَن تلقائياً عند الفتح والتنقّل (D132-ب — مرآة SchedulePage
/// في الويب) والعميل يعرض فقط. إلغاء الحصة أمر مباشر على الريبو.
class ScheduleViewModel extends Notifier<UiState<ScheduleData>> {
  int _weekOffset = 0;

  /// رقم التحميل الحالي — نتيجة توليد/إعادة قراءة متأخرة من تحميل
  /// سابق (تنقّل أسرع من الشبكة) لا تكتب فوق حالة التحميل الأحدث.
  int _loadSeq = 0;

  @override
  UiState<ScheduleData> build() {
    Future.microtask(load);
    return const UiState.loading();
  }

  static DateTime _sundayOf(DateTime d) {
    final date = DateTime(d.year, d.month, d.day);
    return date.subtract(Duration(days: date.weekday % 7));
  }

  Future<void> load() async {
    await _load();
  }

  /// تحميل الأسبوع الحالي مع ضمان التوليد (D132-ب — مرآة الويب):
  /// قراءات الحصص والإجازات والمجموعات تنطلق بالتوازي، والتوليد
  /// ينطلق فور وصول المجموعات بالتوازي مع قراءة الحصص — الكلفة
  /// max(توليد، قراءة) بدل مجموعهما. التوليد لا يحبس الشاشة لو
  /// الحصص موجودة فعلاً (idempotent ولا يضيف شيئاً في الفتح
  /// العادي)؛ ولو لا حصص بعد — شهر/مجموعة جديدة — ننتظره فلا تظهر
  /// قائمة ناقصة. بعد نجاح التوليد إعادة قراءة واحدة لالتقاط حصص
  /// الشهور المولودة للتو. فشل التوليد (بعد إعادة محاولات الريبو)
  /// يظهر حالة خطأ مصممة كالويب (`genQ.error` خطأ أساسي عنده)،
  /// لا خطأ خاماً أبداً. يعيد الخطأ أو null لزر التحديث اليدوي.
  Future<AppError?> _load() async {
    final seq = ++_loadSeq;
    state = const UiState.loading();
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final today = ref.read(nowProvider)();
      final weekStart =
          _sundayOf(today).add(Duration(days: _weekOffset * 7));
      final weekEnd = weekStart.add(const Duration(days: 6));
      // شهور التوليد: النافذة الافتراضية (ماضٍ/حالي/قادم) + شهور
      // مدى العرض — فالتنقّل لأي أسبوع يولّد حصصه عند الحاجة.
      final neededMonths = <String>{
        ...generationWindowMonths(today),
        ...monthsCovering(weekStart, weekEnd),
      }.toList()
        ..sort();
      final scheduleRepo = ref.read(scheduleRepositoryProvider);
      final sessionsF =
          scheduleRepo.sessionsInRange(teacherId, weekStart, weekEnd);
      final holidaysF = scheduleRepo.holidays(teacherId);
      final groupsF = ref.read(groupsRepositoryProvider).list(teacherId);
      // التوليد ينتظر المجموعات فقط؛ خطؤه يُلتقط هنا فلا يضيع
      // كخطأ async غير معالَج لو فشلت قراءة أخرى قبله.
      final generationErrorF = groupsF
          .then(
            (groups) => scheduleRepo.ensureSessionsGenerated(
                teacherId, groups, neededMonths,),
          )
          .then<Object?>((_) => null, onError: (Object e) => e);
      final (sessions, holidays, groups) =
          await (sessionsF, holidaysF, groupsF).wait;
      ScheduleData dataWith(List<Session> s) => ScheduleData(
            weekStart: weekStart,
            sessions: s,
            holidays: holidays,
            groupNames: {for (final g in groups) g.id: g.name},
          );
      if (sessions.isNotEmpty && seq == _loadSeq) {
        // حصص موجودة: الشاشة تظهر الآن والتوليد يكمل خلفها.
        state = UiState.data(dataWith(sessions));
      }
      final generationError = await generationErrorF;
      if (generationError != null) throw generationError;
      // إعادة قراءة بعد التوليد — حصص الشهور الجديدة تظهر.
      final fresh =
          await scheduleRepo.sessionsInRange(teacherId, weekStart, weekEnd);
      if (seq == _loadSeq) {
        state = UiState.data(dataWith(fresh));
      }
      return null;
    } on AppError catch (e) {
      if (seq == _loadSeq) state = UiState.error(e);
      return e;
    } catch (_) {
      final error = AppError.unknown();
      if (seq == _loadSeq) state = UiState.error(error);
      return error;
    }
  }

  Future<void> nextWeek() async {
    _weekOffset++;
    await load();
  }

  Future<void> prevWeek() async {
    _weekOffset--;
    await load();
  }

  Future<void> thisWeek() async {
    _weekOffset = 0;
    await load();
  }

  bool get isCurrentWeek => _weekOffset == 0;

  /// تحديث الحصص من جداول المجموعات — مرآة `refreshAll` في الويب:
  /// مسح ذاكرة جلسة التوليد ثم إعادة تحميل تضمن التوليد كاملاً
  /// (RPC بـ`p_months` لشهور النافذة والمدى) وتعيد قراءة الحصص.
  Future<AppError?> refreshFromGroups() async {
    ref.read(scheduleRepositoryProvider).resetGenerationCache();
    return _load();
  }

  /// إلغاء حصة — يعيد AppError عند الفشل وnull عند النجاح.
  Future<AppError?> cancelSession(String sessionId) async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      await ref
          .read(scheduleRepositoryProvider)
          .cancelSession(teacherId, sessionId);
      await load();
      return null;
    } on AppError catch (e) {
      return e;
    } catch (_) {
      return AppError.unknown();
    }
  }
}

final scheduleViewModelProvider =
    NotifierProvider<ScheduleViewModel, UiState<ScheduleData>>(
  ScheduleViewModel.new,
);
