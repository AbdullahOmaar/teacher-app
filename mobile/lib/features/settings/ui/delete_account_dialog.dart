import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/settings/ui/delete_account_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// ترجمة خطأ الحذف لعرضه — مفاتيح الحذف (`settings.deleteAccount*`
/// في الويب) بلا مقابل في ARB بعد، فنصوصها هنا حرفيًا من
/// `src/i18n/ar/settings.ts` (استثناء موثّق على نمط نصوص المساعد
/// في F2-T3) حتى يضيفها الخط أ بمفاتيح ARB؛ وأي خطأ آخر يمرّ
/// عبر `localizeAppError` كالمعتاد.
String deleteAccountErrorMessage(AppLocalizations l10n, AppError error) {
  return switch (error.arbKey) {
    'settings_delete_account_demo_blocked' =>
      'الحساب التجريبي العام لا يمكن حذفه.',
    'settings_delete_account_mismatch' =>
      'البريد المكتوب للتأكيد لا يطابق بريد حسابك — راجعه وحاول مجددًا.',
    'settings_delete_account_already_deleted' =>
      'الحساب ده محذوف بالفعل — لا يمكن تكرار الحذف.',
    'settings_delete_account_no_profile' =>
      'لا يوجد ملف مدرس مرتبط بهذا الحساب.',
    'settings_delete_account_not_authenticated' =>
      'انتهت الجلسة — سجّل دخولك أولاً.',
    'settings_delete_account_bad_report' =>
      'ردّ غير متوقع من الخادم — لم يُحذف شيء.',
    'settings_delete_account_failed' =>
      'تعذّر حذف الحساب — بياناتك لم تتغير. حاول مجددًا.',
    _ => localizeAppError(l10n, error),
  };
}

/// حوار حذف الحساب — التأكيد المزدوج الإلزامي (عقود §8-4):
/// زر مسلّح ← كتابة بريد الحساب كاملاً + كلمة السر ← تأكيد نهائي.
/// النصوص حرفيًا من `src/i18n/ar/settings.ts` (`deleteAccount*`) —
/// استثناء موثّق: مفاتيح الحذف بلا مقابل في ARB بعد (انظر جسم PR).
/// بعد النجاح: رسالة تأكيد + انتقال لصفحة الدخول (الجلسة مقطوعة
/// خادميًا أصلاً — كما في `DeleteAccountCard.tsx`).
class DeleteAccountDialog extends ConsumerStatefulWidget {
  const DeleteAccountDialog({super.key});

  @override
  ConsumerState<DeleteAccountDialog> createState() =>
      _DeleteAccountDialogState();
}

class _DeleteAccountDialogState
    extends ConsumerState<DeleteAccountDialog> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _canConfirm = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _onFieldChanged() {
    final canConfirm = _emailController.text.trim().isNotEmpty &&
        _passwordController.text.isNotEmpty;
    if (canConfirm != _canConfirm) {
      setState(() => _canConfirm = canConfirm);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(deleteAccountViewModelProvider);
    final viewModel = ref.read(deleteAccountViewModelProvider.notifier);

    return AlertDialog(
      title: const Text('حذف الحساب'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (state.done) ...[
              const Text(
                'تم حذف حسابك — تم تسجيل خروجك وستُمسح بياناتك نهائيًا بعد 30 يومًا.',
              ),
            ] else if (!state.armed) ...[
              const Text(
                'حذف حسابك يوقف حساب الدخول وكل سناترك فورًا ويخفي كل بياناتك — الطلاب والمجموعات والفواتير والمدفوعات والحضور والإعدادات. البيانات نفسها تُحفظ 30 يومًا (فترة سماح للتراجع عبر إدارة المنصة) ثم تُمسح نهائيًا.',
              ),
              const SizedBox(height: 12),
              const Text(
                'قبل الحذف: نزّل نسخة احتياطية كاملة من صفحة النسخ الاحتياطي.',
              ),
            ] else ...[
              const Text(
                'سيتم تسجيل خروجك من كل الأجهزة فورًا ولن تستطيع الدخول مجددًا — التراجع خلال 30 يومًا يتم عبر إدارة المنصة فقط.',
              ),
              const SizedBox(height: 16),
              AppTextField(
                label: 'للتأكيد: اكتب بريد حسابك بالكامل',
                controller: _emailController,
                hint: 'example@mail.com',
                keyboardType: TextInputType.emailAddress,
                onChanged: (_) => _onFieldChanged(),
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'كلمة السر الحالية (للتأكيد)',
                controller: _passwordController,
                hint: 'اكتب كلمة السر',
                obscureText: true,
                onChanged: (_) => _onFieldChanged(),
              ),
            ],
            if (state.error != null) ...[
              const SizedBox(height: 12),
              FormError(
                message: deleteAccountErrorMessage(l10n, state.error!),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (state.done)
          AppButton(
            label: 'العودة لتسجيل الدخول',
            onPressed: () => context.go('/login'),
          )
        else if (!state.armed) ...[
          TextButton(
            onPressed: () => context.pop(),
            child: Text(l10n.settings_cancel),
          ),
          AppButton(
            label: 'أريد حذف حسابي',
            variant: AppButtonVariant.danger,
            onPressed: viewModel.arm,
          ),
        ] else ...[
          TextButton(
            onPressed: state.busy ? null : viewModel.disarm,
            child: Text(l10n.settings_cancel),
          ),
          AppButton(
            label: 'تأكيد حذف الحساب',
            variant: AppButtonVariant.danger,
            loading: state.busy,
            onPressed: _canConfirm && !state.busy
                ? () => viewModel.confirm(
                      password: _passwordController.text,
                      confirmationEmail: _emailController.text,
                    )
                : null,
          ),
        ],
      ],
    );
  }
}
