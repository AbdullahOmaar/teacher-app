import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/schedule/domain/models/session.dart';

/// بيانات منتقي حصة الحضور ليوم واحد — مرآة سلسلة الويب
/// (`AttendancePage`: مجموعات ← توليد ← حصص اليوم المختار).
class AttendancePickerData {
  const AttendancePickerData({
    required this.date,
    required this.sessions,
    required this.groupNames,
    required this.groupsEmpty,
  });

  /// اليوم المختار (منتصف الليل المحلي).
  final DateTime date;

  /// حصص اليوم مرتبة بوقت البدء — الملغاة ظاهرة بشارتها كما الويب.
  final List<Session> sessions;
  final Map<String, String> groupNames;

  /// لا مجموعات أصلًا — حالة فراغ مختلفة عن «يوم بلا حصص» (الويب).
  final bool groupsEmpty;

  String groupName(String groupId) => groupNames[groupId] ?? '';
}

/// فيوموديل منتقي الحضور (`/attendance`) — اختيار تاريخ ثم حصة من
/// حصص اليوم، والانتقال لشاشة الحصة القائمة (`/attendance/:id`).
/// التوليد عند الفتح كما الويب: حصص الشهور تُولّد خادميًا قبل قراءة
/// اليوم فلا يظهر يوم فارغ كذبًا؛ فشل أي حلقة في السلسلة = حالة
/// خطأ مصممة بزر إعادة محاولة يعيد السلسلة نفسها (MR-D57).
class AttendancePickerViewModel
    extends Notifier<UiState<AttendancePickerData>> {
  DateTime? _selectedDate;
  int _loadSeq = 0;

  /// التاريخ المختار الحالي — يبقى ظاهرًا في زر التاريخ حتى أثناء
  /// التحميل/الخطأ كما بطاقة منتقي الويب.
  DateTime get selectedDate => _selectedDate ?? _dayOf(ref.read(nowProvider)());

  static DateTime _dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  UiState<AttendancePickerData> build() {
    Future.microtask(load);
    return const UiState.loading();
  }

  Future<void> load() async {
    final date = selectedDate;
    _selectedDate = date;
    final seq = ++_loadSeq;
    state = const UiState.loading();
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final groups = await ref.read(groupsRepositoryProvider).list(teacherId);
      final scheduleRepo = ref.read(scheduleRepositoryProvider);
      // توليد قبل قراءة اليوم (الويب: dayQ معطّلة حتى genQ.isSuccess).
      // بلا مجموعات لا شيء يُولّد — نتخطى النداء ونعرض فراغ المجموعات.
      if (groups.isNotEmpty) {
        await scheduleRepo.generateTeacherSessions(teacherId);
      }
      final sessions =
          await scheduleRepo.sessionsInRange(teacherId, date, date);
      if (seq != _loadSeq) return;
      sessions.sort((a, b) => a.startTime.compareTo(b.startTime));
      state = UiState.data(
        AttendancePickerData(
          date: date,
          sessions: sessions,
          groupNames: {for (final g in groups) g.id: g.name},
          groupsEmpty: groups.isEmpty,
        ),
      );
    } on AppError catch (e) {
      if (seq != _loadSeq) return;
      state = UiState.error(e);
    } catch (_) {
      if (seq != _loadSeq) return;
      state = UiState.error(AppError.unknown());
    }
  }

  /// تغيير التاريخ يعيد السلسلة لليوم الجديد (الويب: handleDateChange
  /// يصفّر الحصة المختارة — هنا القائمة كلها لليوم الجديد).
  Future<void> selectDate(DateTime date) async {
    _selectedDate = _dayOf(date);
    await load();
  }
}

final attendancePickerViewModelProvider =
    NotifierProvider<AttendancePickerViewModel, UiState<AttendancePickerData>>(
  AttendancePickerViewModel.new,
);
