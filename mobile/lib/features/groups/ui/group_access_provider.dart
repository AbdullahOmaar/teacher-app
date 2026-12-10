import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';

/// دور المستخدم الحالي في مساحة العمل وصلاحياته — مرآة
/// `useCurrentTeacher` في الويب في حدود ما تحتاجه المجموعات:
/// المالك بملكية مساحة العمل، والمساعد بصف عضويته وصلاحياته الخمس.
/// فجوة عقد مسماة: بوابة التفعيل (`account_activated` +
/// RPC `workspace_activated` — 0091) لا مقابل لها في عقود فلاتر
/// بعد، فلا حارس تفعيل هنا؛ الإنفاذ الخادمي قائم كما هو.
class GroupAccess {
  const GroupAccess({required this.isOwner, required this.permissions});

  final bool isOwner;
  final MemberPermissions permissions;

  bool get isAssistant => !isOwner;

  /// إدارة المجموعات (إنشاء) — المالك دائمًا، والمساعد بمفتاحه.
  bool get canManageGroups => isOwner || permissions.canManageGroups;

  /// أي صلاحية تشغيلية — مرآة `canReadOperational` في الويب:
  /// مساعد بلا أي منها لا يقرأ المجموعات أصلاً (RLS) فيرى بطاقة
  /// «لا صلاحية» الصريحة بدل فراغ مضلل.
  bool get canReadOperational =>
      isOwner ||
      permissions.canTakeAttendance ||
      permissions.canManageStudents ||
      permissions.canManageGroups ||
      permissions.canManageGrades;
}

final groupAccessProvider = FutureProvider<GroupAccess>((ref) async {
  final teacherId = await ref.watch(currentTeacherIdProvider.future);
  final workspace =
      await ref.watch(teacherRepositoryProvider).currentWorkspace();
  final uid = ref.watch(authGatewayProvider).currentUserId;
  if (uid != null && workspace.ownerUserId == uid) {
    return const GroupAccess(
      isOwner: true,
      permissions: MemberPermissions.defaults,
    );
  }
  final members =
      await ref.watch(teacherRepositoryProvider).listMembers(teacherId);
  for (final m in members) {
    if (m.userId != null && m.userId == uid) {
      return GroupAccess(isOwner: false, permissions: m.permissions);
    }
  }
  return const GroupAccess(isOwner: false, permissions: MemberPermissions());
});
