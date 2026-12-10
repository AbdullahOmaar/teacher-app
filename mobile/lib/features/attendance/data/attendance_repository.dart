import 'package:mister/features/attendance/domain/models/attendance.dart';
import 'package:mister/features/schedule/domain/models/session.dart';

/// عقود F1-T1 v1.1 (§3) — واجهة AttendanceRepository.
/// الـSSOT للحضور — الكاش والطابور هنا لا في الشاشة.
abstract class AttendanceRepository {
  Future<List<Session>> todaySessions(String teacherId);
  Future<List<AttendanceRecord>> roster(String teacherId, String sessionId);
  Future<void> saveValue(String teacherId, String sessionId, String studentId,
      AttendanceValue value,);

  // --- الأوفلاين ---
  Future<void> enqueue(String teacherId, String sessionId, String studentId,
      AttendanceValue value,);
  Future<List<QueuedAttendanceItem>> pendingQueue();

  /// تصريف الطابور بالترتيب — §2-7.
  Future<SyncResult> syncNow();
  Stream<SyncStatus> get syncStatus;

  /// left_at (0012).
  Future<void> markLeft(String teacherId, String sessionId, String studentId);

  /// التراجع عن انصراف مسجل (تنبيه المغادرة المولّد يبقى — 0012).
  Future<void> clearLeft(String teacherId, String sessionId, String studentId);

  /// جهات اتصال أولياء الأمور المرتبطة (guardian_students) لطلاب
  /// القائمة — مرآة `fetchGuardianContacts` في الويب: أول ارتباط
  /// لكل طالب يكسب، والغياب يسقط لحقول الطالب في الواجهة.
  Future<Map<String, GuardianContact>> guardianContacts(
    String teacherId,
    List<String> studentIds,
  );

  /// هل صدرت فواتير شهر هذه الحصة لمجموعتها؟ (تنبيه المرجع §3.2 —
  /// مرآة `fetchMonthHasInvoices` في الويب).
  Future<bool> monthHasInvoices(
    String teacherId,
    String groupId,
    DateTime sessionDate,
  );
}
