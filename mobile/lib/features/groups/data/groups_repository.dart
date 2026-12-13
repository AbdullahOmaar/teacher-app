import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/groups/domain/session_resync.dart';

/// عقود F1-T1 v1.1 (§3) — واجهة GroupsRepository.
/// مزامنة الويب 2026-12-10: إلغاء أرشفة/حذف نهائي ببصمة، حذف
/// طلب انتظار، وإعادة مزامنة الحصص بعد تعديل المواعيد — مرآة
/// `src/features/groups/api.ts` + `sessionResync.ts`.
abstract class GroupsRepository {
  Future<List<Group>> list(String teacherId);
  Future<Group?> get(String teacherId, String groupId);
  Future<Group> create(String teacherId, GroupInput input);
  Future<Group> update(String teacherId, String groupId, GroupInput input);

  /// أرشفة لا حذف (0007) — مرآة `setGroupArchived(archived: true)`
  /// مع تسجيل نشاط `group_archived`.
  Future<void> archive(String teacherId, String groupId);

  /// إلغاء الأرشفة — مرآة `setGroupArchived(archived: false)` مع
  /// تسجيل نشاط `group_unarchived`.
  Future<void> unarchive(String teacherId, String groupId);

  /// بصمة المجموعة (تسجيلات/حصص/فواتير/تقييمات/انتظار) — أساس
  /// قرار الحذف النهائي؛ للمالك فقط عمليًا (الفواتير محجوبة RLS).
  Future<GroupFootprint> footprint(String teacherId, String groupId);

  /// حذف نهائي لمجموعة فارغة تمامًا — مرآة `deleteGroup` مع تسجيل
  /// نشاط `group_deleted`. قيد restrict على الفواتير حارس قاعدي.
  Future<void> deleteGroup(String teacherId, String groupId);

  /// إعادة مزامنة الحصص القادمة على مواعيد المجموعة الحالية بعد
  /// تعديلها — مرآة `resyncGroupSessions` (MR-D126).
  Future<ResyncResult> resyncSessions(String teacherId, Group group);

  /// 🆕 عقود v1.2 — أعضاء المجموعة (roster من fetchGroupRoster).
  Future<List<GroupMember>> listMembers(String teacherId, String groupId);
  Future<List<GroupWaitlist>> listWaitlist(String teacherId, String groupId);

  /// 🆕 عقود v1.2 — إضافة انتظار (source افتراضي 'manual' خادميًا).
  /// الاسم/الملاحظة منظفان والموبايل موحّد الصيغة ومتحقق منه —
  /// مرآة `addWaitlistEntry` (MR-D76): رقم غير صالح = خطأ بمفتاح
  /// `groups_wl_phone_error`، والفارغ مسموح.
  Future<GroupWaitlist> addWaitlistEntry(
    String teacherId,
    String groupId,
    WaitlistInput input,
  );

  /// حذف طلب انتظار — مرآة `deleteWaitlistEntry`.
  Future<void> deleteWaitlistEntry(String teacherId, String entryId);
}
