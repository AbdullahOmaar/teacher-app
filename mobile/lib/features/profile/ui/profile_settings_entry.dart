import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';

/// مدخل الصفحة الشخصية في الإعدادات — مزامنة 2026-12-10، مرآة
/// `ProfileSettingsCard.tsx`: يختفي لغير المالك (المساعد)، وعند
/// حالة فيتشر `hidden`، وعند غياب بيانات الاستحقاق (تحميل/خطأ/
/// مفقودة — لا يظهر على الجهل). شارة «برو» + تلميح القفل عند عدم
/// الاستحقاق؛ والتنقّل للإدارة يعمل حتى وهو مقفول.
class ProfileSettingsEntry {
  const ProfileSettingsEntry({required this.entitled});

  final bool entitled;
}

final profileSettingsEntryProvider =
    FutureProvider.autoDispose<ProfileSettingsEntry?>((ref) async {
  try {
    final uid = ref.read(authGatewayProvider).currentUserId;
    if (uid == null) return null;
    final workspace =
        await ref.read(teacherRepositoryProvider).currentWorkspace();
    if (workspace.ownerUserId != uid) return null;
    final teacherId = await ref.read(currentTeacherIdProvider.future);
    final entitlements =
        await ref.read(planRepositoryProvider).myEntitlements(teacherId);
    if (entitlements == null) return null;
    final state = entitlements.states['personal_page'];
    if (state == 'hidden') return null;
    return ProfileSettingsEntry(
      entitled: state != null
          ? state == 'working'
          : entitlements.personalPage,
    );
  } catch (_) {
    // أي فشل = مخفي (لا يظهر على الجهل — مرآة الويب).
    return null;
  }
});
