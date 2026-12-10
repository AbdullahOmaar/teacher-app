import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/auth/domain/auth_validation.dart';
import 'package:mister/features/auth/ui/handle_field.dart';
import 'package:mister/features/auth/ui/onboarding_view_model.dart';
import 'package:mister/features/profile/data/profile_validators.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة إكمال الإعداد (Onboarding) — مرآة `Onboarding.tsx` في
/// الويب: تظهر لمستخدم مسجل دخوله لكن لا يوجد له صف teachers
/// بعد — غالبًا لأن تأكيد البريد أجّل إنشاء الملف. تُنشئ صف
/// المدرّس + إعداداته الافتراضية بمعرّف المستخدم الحالي فقط.
class OnboardingView extends ConsumerStatefulWidget {
  const OnboardingView({super.key});

  @override
  ConsumerState<OnboardingView> createState() => _OnboardingViewState();
}

class _OnboardingViewState extends ConsumerState<OnboardingView> {
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _handle;
  late final List<String> _suggestions;
  HandleCheckState _handleCheck =
      const HandleCheckState(HandleCheckKind.idle);

  @override
  void initState() {
    super.initState();
    final gateway = ref.read(authGatewayProvider);
    // التعبئة من بيانات الحساب (3A-931) — نفس الشاشة لكل المصادر.
    final prefill = onboardingPrefill(
      userMetadata: gateway.currentUserMetadata,
      userPhone: gateway.currentUserPhone,
    );
    _name = TextEditingController(text: prefill.displayName);
    _phone = TextEditingController(text: prefill.phone);
    _suggestions =
        suggestHandles(prefill.displayName, gateway.currentUserEmail ?? '');
    _handle = TextEditingController(
      text: _suggestions.isEmpty ? '' : _suggestions.first,
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _handle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final state = ref.watch(onboardingViewModelProvider);
    final gateway = ref.watch(authGatewayProvider);
    final identity = gateway.currentUserEmail ?? gateway.currentUserPhone ?? '';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: colors.soft,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.school_outlined,
                  size: 28,
                  color: colors.primaryDark,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.auth_onboarding_title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: l10n.auth_onboarding_body_before),
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        identity,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.6,
                          color: colors.muted,
                        ),
                      ),
                    ),
                  ),
                  TextSpan(text: l10n.auth_onboarding_body_after),
                ],
              ),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.6,
                color: colors.muted,
              ),
            ),
            if (state.error != null) ...[
              const SizedBox(height: 16),
              FormError(message: localizeAppError(l10n, state.error!)),
            ],
            if (state.pendingHandle != null) ...[
              const SizedBox(height: 16),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: colors.soft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  l10n.auth_handle_pending_activation(state.pendingHandle!),
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.6,
                    color: colors.primaryDark,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 20),
            AppTextField(
              label: l10n.auth_teacher_name_label,
              controller: _name,
              hint: l10n.auth_teacher_name_placeholder,
              enabled: !state.busy,
            ),
            const SizedBox(height: 16),
            Directionality(
              textDirection: TextDirection.ltr,
              child: AppTextField(
                label: l10n.auth_phone_label,
                controller: _phone,
                hint: '01xxxxxxxxx',
                keyboardType: TextInputType.phone,
                enabled: !state.busy,
              ),
            ),
            const SizedBox(height: 16),
            HandleField(
              controller: _handle,
              suggestions: _suggestions,
              onCheckChange: (check) => _handleCheck = check,
            ),
            const SizedBox(height: 20),
            AppButton(
              label: state.busy
                  ? l10n.auth_creating_profile
                  : l10n.auth_create_profile_submit,
              full: true,
              loading: state.busy,
              icon: Icons.check,
              onPressed: state.busy
                  ? null
                  : () => ref
                      .read(onboardingViewModelProvider.notifier)
                      .submit(
                        displayName: _name.text,
                        phone: _phone.text,
                        handle: _handle.text.trim(),
                        handleCheck: _handleCheck,
                      ),
            ),
            const SizedBox(height: 8),
            AppButton(
              label: l10n.auth_sign_out,
              variant: AppButtonVariant.ghost,
              full: true,
              onPressed: state.busy
                  ? null
                  : () => ref
                      .read(onboardingViewModelProvider.notifier)
                      .signOut(),
            ),
          ],
        ),
      ),
    );
  }
}
