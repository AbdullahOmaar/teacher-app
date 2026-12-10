import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';

/// صلاحيات جلسة الطلاب — مرآة `resolveActivePermissions` +
/// `canReadOperational` في الويب: المالك يملك الكل ضمنًا، والمساعد
/// من صف عضويته النشطة، وبلا صف = لا صلاحيات.
class StudentsAccess {
  const StudentsAccess({
    required this.isAssistant,
    required this.permissions,
    this.studentsAtLimit = false,
    this.studentsLimit,
    this.studentsUsed = 0,
  });

  /// الافتراضي عند تعذر الحسم (وضع وهمي/فشل قراءة): لا حجب واجهة
  /// بناءً على حالة مجهولة — RLS هي الحارس الفعلي كما في الويب.
  static const ownerLike = StudentsAccess(
    isAssistant: false,
    permissions: MemberPermissions(
      canTakeAttendance: true,
      canManageStudents: true,
      canManageGroups: true,
      canManageGrades: true,
      canViewMoney: true,
    ),
  );

  final bool isAssistant;
  final MemberPermissions permissions;
  final bool studentsAtLimit;
  final int? studentsLimit;
  final int studentsUsed;

  bool get canManageStudents => permissions.canManageStudents;

  /// أي صلاحية تشغيلية واحدة تفتح قراءة الطلاب (0079).
  bool get canReadOperational =>
      permissions.canTakeAttendance ||
      permissions.canManageStudents ||
      permissions.canManageGroups ||
      permissions.canManageGrades;
}

/// يحسم دور الجلسة وصلاحياتها وحد خطة الطلاب لمساحة العمل.
Future<StudentsAccess> resolveStudentsAccess(
  Ref ref,
  String teacherId,
) async {
  var access = StudentsAccess.ownerLike;
  try {
    final workspace =
        await ref.read(teacherRepositoryProvider).currentWorkspace();
    final uid = ref.read(authGatewayProvider).currentUserId;
    if (uid != null && workspace.ownerUserId != uid) {
      final members =
          await ref.read(teacherRepositoryProvider).listMembers(teacherId);
      TeacherMember? mine;
      for (final m in members) {
        if (m.userId == uid && m.status == MemberStatus.active) mine = m;
      }
      access = StudentsAccess(
        isAssistant: true,
        permissions: mine?.permissions ?? const MemberPermissions(),
      );
    }
  } catch (_) {
    access = StudentsAccess.ownerLike;
  }
  try {
    final usage = await ref.read(planRepositoryProvider).usageSummary(
          teacherId,
        );
    if (usage != null) {
      access = StudentsAccess(
        isAssistant: access.isAssistant,
        permissions: access.permissions,
        studentsAtLimit: usage.students.atLimit,
        studentsLimit: usage.students.limit,
        studentsUsed: usage.students.used,
      );
    }
  } catch (_) {
    // غياب ملخص الاستخدام = لا حاجز استباقي (حارس الحفظ قائم).
  }
  return access;
}
