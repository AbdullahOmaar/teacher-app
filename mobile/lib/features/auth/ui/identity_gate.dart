import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/auth/ui/account_deleted_view.dart';
import 'package:mister/features/auth/ui/onboarding_view.dart';

/// بوابة الهوية في الغلاف — مرآة ترتيب `AppShell` في الويب:
/// حساب محذوف (0075) ← شاشة الحذف المصممة؛ حلّ الهوية جارٍ ←
/// تحميل؛ لا ملف مدرّس ← إكمال الحساب (Onboarding)؛ غير ذلك
/// المحتوى. أخطاء الحلّ الأخرى (شبكة/جلسة) تمرّ للمحتوى —
/// كل شاشة تعرض خطأها المصمم بنفسها كما قبل البوابة.
/// عند حلّ مساحة مفعّلة يُطبَّق اسم المستخدم المعلّق (D121)
/// بأفضل جهد — مرآة تطبيق الويب عند حلّ الهوية.
class IdentityGate extends ConsumerStatefulWidget {
  const IdentityGate({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<IdentityGate> createState() => _IdentityGateState();
}

class _IdentityGateState extends ConsumerState<IdentityGate> {
  String? _pendingAppliedFor;

  void _applyPendingHandle(String teacherId) {
    if (_pendingAppliedFor == teacherId) return;
    _pendingAppliedFor = teacherId;
    try {
      final repository = ref.read(teacherRepositoryProvider);
      repository.currentWorkspace().then(
            repository.applyPendingHandleIfActivated,
            onError: (Object _) {},
          );
    } catch (_) {
      // بلا عميل مهيأ: لا معلّق يُطبّق — بأفضل جهد دائمًا.
    }
  }

  @override
  Widget build(BuildContext context) {
    final deletedAt = ref.watch(accountDeletedAtProvider);
    final deleted = deletedAt.valueOrNull;
    if (deleted != null) {
      return AccountDeletedView(deletedAt: deleted);
    }

    final identity = ref.watch(currentTeacherIdProvider);
    return identity.when(
      data: (teacherId) {
        _applyPendingHandle(teacherId);
        return widget.child;
      },
      loading: () => const LoadingState(),
      error: (error, _) {
        if (error is AppError && error.kind == AppErrorKind.noTeacher) {
          return const OnboardingView();
        }
        return widget.child;
      },
    );
  }
}
