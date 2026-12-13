import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/groups/ui/group_access_provider.dart';
import 'package:mister/features/groups/ui/groups_list_view_model.dart';
import 'package:mister/features/students/domain/models/student.dart';

/// بيانات تفاصيل مجموعة — مرآة `GroupDetailPage.tsx`: المجموعة +
/// كل المجموعات (تعارض التعديل) + الروستر + الانتظار + الدور +
/// البصمة (للمالك فقط؛ خطؤها حالة منفصلة لا تكسر الصفحة).
class GroupMembersData {
  const GroupMembersData({
    required this.group,
    required this.groups,
    required this.members,
    required this.waitlist,
    required this.access,
    required this.teacherId,
    this.footprint,
    this.footprintError = false,
  });

  /// null = مجموعة غير موجودة (فراغ مهذب).
  final Group? group;
  final List<Group> groups;
  final List<GroupMember> members;
  final List<GroupWaitlist> waitlist;
  final GroupAccess access;
  final String teacherId;

  /// بصمة الحذف — null أثناء التحميل/للمساعد/عند الخطأ.
  final GroupFootprint? footprint;
  final bool footprintError;

  int get waitlistCount => waitlist.length;

  /// النشطون فقط لشريط السعة (موقوف لا يشغل كرسيًا — MR-D32).
  int get activeCount => members.where((m) => !m.studentPaused).length;
}

/// فيوموديل تفاصيل المجموعة (family بمعرّف المجموعة).
class GroupMembersViewModel
    extends FamilyNotifier<UiState<GroupMembersData>, String> {
  @override
  UiState<GroupMembersData> build(String groupId) {
    Future.microtask(load);
    return const UiState.loading();
  }

  Future<void> load() async {
    state = const UiState.loading();
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final access = await ref.read(groupAccessProvider.future);
      final repo = ref.read(groupsRepositoryProvider);
      final group = await repo.get(teacherId, arg);
      if (group == null) {
        state = UiState.data(
          GroupMembersData(
            group: null,
            groups: const [],
            members: const [],
            waitlist: const [],
            access: access,
            teacherId: teacherId,
          ),
        );
        return;
      }
      final groups = await repo.list(teacherId);
      final members = await repo.listMembers(teacherId, arg);
      final waitlist = await repo.listWaitlist(teacherId, arg);
      GroupFootprint? footprint;
      var footprintError = false;
      if (access.isOwner) {
        try {
          footprint = await repo.footprint(teacherId, arg);
        } catch (_) {
          footprintError = true;
        }
      }
      state = UiState.data(
        GroupMembersData(
          group: group,
          groups: groups,
          members: members,
          waitlist: waitlist,
          access: access,
          teacherId: teacherId,
          footprint: footprint,
          footprintError: footprintError,
        ),
      );
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }

  Future<AppError?> _run(Future<void> Function(String teacherId) action) async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      await action(teacherId);
      ref.invalidate(groupsListViewModelProvider);
      await load();
      return null;
    } on AppError catch (e) {
      return e;
    } catch (_) {
      return AppError.unknown();
    }
  }

  Future<AppError?> archive() => _run(
        (teacherId) =>
            ref.read(groupsRepositoryProvider).archive(teacherId, arg),
      );

  Future<AppError?> unarchive() => _run(
        (teacherId) =>
            ref.read(groupsRepositoryProvider).unarchive(teacherId, arg),
      );

  /// حذف نهائي — بلا إعادة تحميل التفاصيل (الشاشة تغادر للقائمة).
  Future<AppError?> deleteGroup() async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      await ref.read(groupsRepositoryProvider).deleteGroup(teacherId, arg);
      ref.invalidate(groupsListViewModelProvider);
      return null;
    } on AppError catch (e) {
      return e;
    } catch (_) {
      return AppError.unknown();
    }
  }

  Future<AppError?> addWaitlist(WaitlistInput input) => _run(
        (teacherId) => ref
            .read(groupsRepositoryProvider)
            .addWaitlistEntry(teacherId, arg, input),
      );

  Future<AppError?> deleteWaitlist(String entryId) => _run(
        (teacherId) => ref
            .read(groupsRepositoryProvider)
            .deleteWaitlistEntry(teacherId, entryId),
      );

  /// قبول طلب انتظار — مرآة `acceptWaitlistEntry` في الويب: يُنشأ
  /// الطالب (رقم الانتظار موبايل ولي الأمر) وتُنقل ملاحظة التجربة/
  /// الحجز لملاحظة المستوى، يُسجَّل، ثم يُحذف الطلب. فشل خطوة بعد
  /// الإنشاء يبقي الطلب للمحاولة (التسجيل upsert آمن التكرار).
  /// [trialNote]/[bookingNote] نصا ARB مخزّنان يمررهما العرض.
  Future<AppError?> acceptWaitlist(
    GroupWaitlist entry, {
    required String trialNote,
    required String? bookingNote,
  }) =>
      _run((teacherId) async {
        final levelBits = [
          if (entry.wantsTrial) trialNote,
          if (entry.source == 'booking_page' && entry.note != null)
            bookingNote
          else
            entry.note,
        ].whereType<String>().where((s) => s.isNotEmpty).toList();
        final students = ref.read(studentsRepositoryProvider);
        final student = await students.create(
          teacherId,
          StudentInput(
            name: entry.name,
            guardianPhone: entry.phone,
            levelNote: levelBits.isEmpty ? null : levelBits.join(' — '),
          ),
        );
        await students.enroll(
          teacherId,
          EnrollmentInput(studentId: student.id, groupId: entry.groupId),
        );
        await ref
            .read(groupsRepositoryProvider)
            .deleteWaitlistEntry(teacherId, entry.id);
      });
}

final groupMembersViewModelProvider = NotifierProvider.family<
    GroupMembersViewModel, UiState<GroupMembersData>, String>(
  GroupMembersViewModel.new,
);
