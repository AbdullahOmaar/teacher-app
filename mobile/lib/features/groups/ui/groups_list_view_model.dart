import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/groups/ui/group_access_provider.dart';

/// بيانات قائمة المجموعات — مجموعات + عدّاد مسجلين لكل مجموعة +
/// دور/صلاحيات المستخدم (لبطاقة «لا صلاحية» وزر الإنشاء).
/// نقطة ربط: عدّ/تسمية «طالب نشط» في PR #374 — مصدر العدّ هنا
/// كما هو على main حتى يدمج، ثم يُستبدل بعدّاده النشط.
class GroupsData {
  const GroupsData({
    required this.groups,
    required this.enrolledCounts,
    required this.access,
  });

  final List<Group> groups;
  final Map<String, int> enrolledCounts;
  final GroupAccess access;

  int enrolledOf(String groupId) => enrolledCounts[groupId] ?? 0;
}

/// فيوموديل قائمة المجموعات — الأرشفة أرشفة لا حذف (عقد §3).
class GroupsListViewModel extends Notifier<UiState<GroupsData>> {
  @override
  UiState<GroupsData> build() {
    Future.microtask(load);
    return const UiState.loading();
  }

  Future<void> load() async {
    state = const UiState.loading();
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final access = await ref.read(groupAccessProvider.future);
      final groups = await ref.read(groupsRepositoryProvider).list(teacherId);
      final enrollments =
          await ref.read(studentsRepositoryProvider).listEnrollments(teacherId);
      final counts = <String, int>{};
      for (final e in enrollments) {
        counts[e.groupId] = (counts[e.groupId] ?? 0) + 1;
      }
      state = UiState.data(
        GroupsData(groups: groups, enrolledCounts: counts, access: access),
      );
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }

  /// أرشفة مجموعة — يعيد AppError عند الفشل وnull عند النجاح.
  Future<AppError?> archive(String groupId) async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      await ref.read(groupsRepositoryProvider).archive(teacherId, groupId);
      await load();
      return null;
    } on AppError catch (e) {
      return e;
    } catch (_) {
      return AppError.unknown();
    }
  }
}

final groupsListViewModelProvider =
    NotifierProvider<GroupsListViewModel, UiState<GroupsData>>(
  GroupsListViewModel.new,
);
