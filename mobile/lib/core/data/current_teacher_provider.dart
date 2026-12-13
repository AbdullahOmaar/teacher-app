import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';

/// نافذة سماح الحساب الجديد — مرآة `useCurrentTeacher.ts`
/// (`NEW_ACCOUNT_GRACE_MS = 45_000`): إنشاء ملف المدرّس عند
/// التسجيل يجري بالتوازي مع أول حلّ هوية، فقد يقرأ الحلّ «لا ملف
/// بعد» قبل اكتمال الإنشاء بلحظات. لحساب عُمره أقل من النافذة لا
/// تُعتبر القراءة الفارغة نهائية: تُعاد المحاولة كل 1.2ث
/// (`GRACE_POLL_MS`) وتبقى الحالة «تحميل» حتى يظهر الملف أو تنقضي
/// النافذة؛ والحسابات القديمة لا تتأثر إطلاقًا (النافذة منقضية
/// لها دائمًا — محاولة واحدة ثم `no-teacher`).
const newAccountGraceMs = 45000;
const gracePollMs = 1200;

/// دالة نقية: هل لحظة `now` داخل نافذة سماح حساب أُنشئ في
/// `createdAt`؟ null = بلا تاريخ ⇒ خارج النافذة دائمًا.
bool inNewAccountGraceWindow({
  required DateTime? createdAt,
  required DateTime now,
}) {
  if (createdAt == null) return false;
  final elapsed = now.difference(createdAt).inMilliseconds;
  return elapsed >= 0 && elapsed < newAccountGraceMs;
}

/// معرّف مساحة العمل الحالية — مصدره الوحيد عقد F1-T1:
/// ‏`TeacherRepository.currentWorkspace()`. الفيوموديلات تستهلك هذا
/// المزوّد فقط؛ وفي وضع البيانات الوهمية يُستبدل بقيمة ثابتة من main.
///
/// نافذة السماح (§9-9 v3.4 — F3-T12): قراءة فارغة (`noTeacher`)
/// داخل النافذة تُعاد محاولتها كل 1.2ث حتى يظهر الملف أو تنقضي
/// النافذة؛ وبعدها يُرمى `noTeacher` فتعرض الواجهة الحالة المصممة.
/// باقي الأخطاء (شبكة/جلسة/…) تنتشر كما هي — مسار `ErrorState`
/// القائم مع إعادة المحاولة.
final currentTeacherIdProvider = FutureProvider<String>((ref) async {
  final repository = ref.watch(teacherRepositoryProvider);
  final createdAt = ref.watch(authGatewayProvider).currentUserCreatedAt;
  while (true) {
    try {
      final workspace = await repository.currentWorkspace();
      return workspace.id;
    } on AppError catch (e) {
      if (e.kind != AppErrorKind.noTeacher) rethrow;
      if (!inNewAccountGraceWindow(
        createdAt: createdAt,
        now: DateTime.now(),
      )) {
        rethrow;
      }
      await Future<void>.delayed(
        const Duration(milliseconds: gracePollMs),
      );
    }
  }
});

/// عضوية المستخدم الحالي في مساحة العمل النشطة (null = مالك) —
/// مرآة دور/صلاحيات `useCurrentTeacher` في الويب. بوابات الواجهة
/// المعتمدة على الدور (حضور المساعد بلا صلاحية) تقرأ من هنا.
final currentMembershipProvider = FutureProvider<TeacherMember?>((ref) {
  return ref.watch(teacherRepositoryProvider).currentMembership();
});

/// تاريخ حذف حساب المستخدم الحالي (0075 — مرآة
/// `useAccountDeletedAt` في الويب): قراءة مستقلة متسامحة عبر
/// الريبو — أي فشل يرجع null فلا حبس. بوابة الهوية في الغلاف
/// تعرض شاشة «الحساب محذوف» المصممة عند وجوده.
final accountDeletedAtProvider = FutureProvider<DateTime?>((ref) async {
  try {
    return await ref.watch(teacherRepositoryProvider).accountDeletedAt();
  } catch (_) {
    // بلا عميل مهيأ (بناء دخاني/بيانات وهمية) بناء سلسلة الريبو
    // نفسه يفشل — متسامحة كما في الويب: لا حبس أبدًا.
    return null;
  }
});
