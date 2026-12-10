import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/attendance/domain/models/attendance.dart';
import 'package:mister/features/finance/domain/models/invoice.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/finance/domain/pay_state.dart';
import 'package:mister/features/grades/domain/models/assessment.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/students/domain/models/student.dart';

// فيوموديلات تبويبات ملف الطالب (المرجع §3.4) — مرآة تبويبات الويب:
// الحضور (StudentAttendanceTab) والمدفوعات (StudentPaymentsTab —
// للمالك فقط) والدرجات (StudentGradesTab). كل تبويب يحمّل عند فتحه
// (family بمعرّف الطالب) وحالاته: تحميل/خطأ مهذب+إعادة/بيانات —
// صفر خطأ خام أبدًا.

/// بطاقة باقة مدفوعة مسبقًا لتسجيل واحد — حساب الويب حرفيًا:
/// المستهلك = حصص p/l/m في المجموعة، والمتبقي لا ينزل تحت صفر.
class PrepaidPackage {
  const PrepaidPackage({
    required this.groupName,
    required this.used,
    required this.total,
    required this.left,
  });

  final String groupName;
  final int used;
  final int total;
  final int left;
}

List<PrepaidPackage> prepaidPackages({
  required List<Enrollment> enrollments,
  required List<Group> groups,
  required List<StudentAttendanceRecord> records,
}) {
  final groupById = {for (final g in groups) g.id: g};
  return [
    for (final e in enrollments)
      if (groupById[e.groupId]?.billingType == BillingType.perSessionPrepaid &&
          e.prepaidSessions != null)
        () {
          final used = records
              .where((r) => r.groupId == e.groupId && isAttended(r.status))
              .length;
          final total = e.prepaidSessions!;
          final left = total - used;
          return PrepaidPackage(
            groupName: groupById[e.groupId]?.name ?? '—',
            used: used,
            total: total,
            left: left < 0 ? 0 : left,
          );
        }(),
  ];
}

class StudentAttendanceData {
  const StudentAttendanceData({required this.records, required this.stats});

  final List<StudentAttendanceRecord> records;
  final StudentAttendanceStats stats;
}

class StudentAttendanceTabViewModel
    extends FamilyNotifier<UiState<StudentAttendanceData>, String> {
  @override
  UiState<StudentAttendanceData> build(String studentId) {
    Future.microtask(load);
    return const UiState.loading();
  }

  Future<void> load() async {
    state = const UiState.loading();
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final repo = ref.read(attendanceRepositoryProvider);
      final results = await Future.wait([
        repo.studentHistory(teacherId, arg),
        repo.studentStats(teacherId, arg),
      ]);
      state = UiState.data(
        StudentAttendanceData(
          records: results[0] as List<StudentAttendanceRecord>,
          stats: results[1] as StudentAttendanceStats,
        ),
      );
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }
}

final studentAttendanceTabProvider = NotifierProvider.family<
    StudentAttendanceTabViewModel, UiState<StudentAttendanceData>, String>(
  StudentAttendanceTabViewModel.new,
);

/// متوسط النسب % عبر كل التقييمات المسجلة — حساب الويب حرفيًا.
int? studentScoresAverage(List<StudentScoreItem> rows) {
  if (rows.isEmpty) return null;
  final sum = rows.fold<int>(0, (s, r) => s + r.pct);
  return (sum / rows.length).round();
}

/// الدرجات بترتيب زمني تصاعدي — لمخطط تطور المستوى.
List<StudentScoreItem> studentScoresChronological(
  List<StudentScoreItem> rows,
) =>
    [...rows]..sort((a, b) => a.assessDate.compareTo(b.assessDate));

class StudentGradesTabViewModel
    extends FamilyNotifier<UiState<List<StudentScoreItem>>, String> {
  @override
  UiState<List<StudentScoreItem>> build(String studentId) {
    Future.microtask(load);
    return const UiState.loading();
  }

  Future<void> load() async {
    state = const UiState.loading();
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      // تنفيذ الدرجات الحقيقي غير مربوط بعد في فلاتر (المزوّد يرمي
      // UnimplementedError خارج وضع البيانات الوهمية — فجوة سابقة
      // مسماة في جسم الـPR): يُلتقط هنا لحالة خطأ مصممة لا كراش.
      final rows = await ref
          .read(gradesRepositoryProvider)
          .studentScores(teacherId, arg);
      state = UiState.data(rows);
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }
}

final studentGradesTabProvider = NotifierProvider.family<
    StudentGradesTabViewModel, UiState<List<StudentScoreItem>>, String>(
  StudentGradesTabViewModel.new,
);

class StudentPaymentsData {
  const StudentPaymentsData({
    required this.isOwner,
    required this.invoices,
    required this.payments,
    required this.summary,
  });

  /// المالية للمالك فقط — المساعد يرى حالة «للمالك فقط» المصممة
  /// (والتبويب مخفي من رقائقه أصلًا كما في الويب).
  final bool isOwner;
  final List<InvoiceListItem> invoices;
  final List<Payment> payments;
  final StudentInvoicesSummary summary;

  InvoiceListItem? invoiceById(String invoiceId) {
    for (final inv in invoices) {
      if (inv.invoiceId == invoiceId) return inv;
    }
    return null;
  }
}

class StudentPaymentsTabViewModel
    extends FamilyNotifier<UiState<StudentPaymentsData>, String> {
  @override
  UiState<StudentPaymentsData> build(String studentId) {
    Future.microtask(load);
    return const UiState.loading();
  }

  Future<void> load() async {
    state = const UiState.loading();
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final workspace =
          await ref.read(teacherRepositoryProvider).currentWorkspace();
      final uid = ref.read(authGatewayProvider).currentUserId;
      final isOwner = uid != null && workspace.ownerUserId == uid;
      if (!isOwner) {
        state = const UiState.data(
          StudentPaymentsData(
            isOwner: false,
            invoices: [],
            payments: [],
            summary: StudentInvoicesSummary(
              dueTotal: 0,
              dueCount: 0,
              totalPaid: 0,
            ),
          ),
        );
        return;
      }
      final repo = ref.read(invoicesRepositoryProvider);
      final results = await Future.wait([
        repo.listForStudent(teacherId, arg),
        repo.paymentsForStudent(teacherId, arg),
      ]);
      final invoices = results[0] as List<InvoiceListItem>;
      state = UiState.data(
        StudentPaymentsData(
          isOwner: true,
          invoices: invoices,
          payments: results[1] as List<Payment>,
          summary: summarizeStudentInvoices(invoices),
        ),
      );
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }

  /// إصدار فواتير شهر لهذا الطالب (شيت الويب) — يعيد النتيجة أو
  /// AppError للعرض داخل الشيت؛ وعند النجاح يعيد تحميل التبويب.
  Future<({({int created, int skipped})? result, AppError? error})>
      issueInvoices({
    required String periodMonth,
    required double discount,
    String? discountNote,
  }) async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final result = await ref.read(invoicesRepositoryProvider).generateMonth(
            teacherId,
            periodMonth,
            studentId: arg,
            discount: discount,
            discountNote: discountNote,
          );
      await load();
      return (result: result, error: null);
    } on AppError catch (e) {
      return (result: null, error: e);
    } catch (_) {
      return (result: null, error: AppError.unknown());
    }
  }
}

final studentPaymentsTabProvider = NotifierProvider.family<
    StudentPaymentsTabViewModel, UiState<StudentPaymentsData>, String>(
  StudentPaymentsTabViewModel.new,
);
