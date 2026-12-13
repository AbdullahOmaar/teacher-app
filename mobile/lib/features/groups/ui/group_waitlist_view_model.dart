import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/groups/ui/group_members_view_model.dart';
import 'package:mister/features/students/domain/models/student.dart';

/// بيانات قائمة انتظار مجموعة.
class GroupWaitlistData {
  const GroupWaitlistData({required this.group, required this.entries});

  final Group? group;
  final List<GroupWaitlist> entries;
}

/// فيوموديل قائمة الانتظار (family بمعرّف المجموعة) — القبول
/// مرآة `acceptWaitlistEntry` في الويب: طالب جديد برقم الانتظار
/// كموبايل ولي أمر + ملاحظة مستوى من التجربة/الحجز، تسجيل، ثم
/// حذف الطلب (فشل لاحق يبقي الطلب للمحاولة).
class GroupWaitlistViewModel
    extends FamilyNotifier<UiState<GroupWaitlistData>, String> {
  @override
  UiState<GroupWaitlistData> build(String groupId) {
    Future.microtask(load);
    return const UiState.loading();
  }

  Future<void> load() async {
    state = const UiState.loading();
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final groupsRepo = ref.read(groupsRepositoryProvider);
      final group = await groupsRepo.get(teacherId, arg);
      final entries = await groupsRepo.listWaitlist(teacherId, arg);
      state = UiState.data(GroupWaitlistData(group: group, entries: entries));
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }

  void _invalidateDetail() =>
      ref.invalidate(groupMembersViewModelProvider(arg));

  /// قبول منتظر — [trialNote]/[bookingNote] نصا ARB مخزّنان من العرض.
  Future<AppError?> accept(
    GroupWaitlist entry, {
    required String trialNote,
    required String? bookingNote,
  }) async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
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
        EnrollmentInput(studentId: student.id, groupId: arg),
      );
      await ref
          .read(groupsRepositoryProvider)
          .deleteWaitlistEntry(teacherId, entry.id);
      _invalidateDetail();
      await load();
      return null;
    } on AppError catch (e) {
      return e;
    } catch (_) {
      return AppError.unknown();
    }
  }

  /// حذف طلب انتظار — مرآة `deleteWaitlistEntry`.
  Future<AppError?> delete(String entryId) async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      await ref
          .read(groupsRepositoryProvider)
          .deleteWaitlistEntry(teacherId, entryId);
      _invalidateDetail();
      await load();
      return null;
    } on AppError catch (e) {
      return e;
    } catch (_) {
      return AppError.unknown();
    }
  }

  /// إضافة منتظر جديد — `addWaitlistEntry` (source الافتراضي 'manual'
  /// خادميًا — لا يُرسل من العميل). يعيد AppError عند الفشل وnull عند النجاح.
  Future<AppError?> add(WaitlistInput input) async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      await ref
          .read(groupsRepositoryProvider)
          .addWaitlistEntry(teacherId, arg, input);
      _invalidateDetail();
      await load();
      return null;
    } on AppError catch (e) {
      return e;
    } catch (_) {
      return AppError.unknown();
    }
  }
}

final groupWaitlistViewModelProvider = NotifierProvider.family<
    GroupWaitlistViewModel, UiState<GroupWaitlistData>, String>(
  GroupWaitlistViewModel.new,
);
