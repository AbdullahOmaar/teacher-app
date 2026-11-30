import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/features/assistant/domain/models/assistant_key.dart';
import 'package:mister/features/assistant/ui/assistant_key_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة مفتاح مزوّد المساعد في الإعدادات (F3-T2 — عقود v3.1
/// §9-1) — مالك فقط. مرآة `AssistantKeyCard.tsx`: منتقي المزوّد
/// (4 مزودين + نماذج افتراضية)؛ حقل نموذج؛ `baseUrl` لـ
/// `openai_compatible` (يشترط `https://` + نموذج)؛ حقل مفتاح
/// write-only يُمسح بعد الحفظ؛ تحقق 8–4096؛ الحفظ يعرض الحالة
/// فقط؛ والحذف بتأكيد خطوتين.
class AssistantKeyView extends ConsumerWidget {
  const AssistantKeyView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(assistantKeyViewModelProvider);
    return Scaffold(
      appBar:
          AppBar(title: Text(AppLocalizations.of(context).assistant_key_title)),
      body: _body(context, ref, state),
    );
  }

  Widget _body(
    BuildContext context,
    WidgetRef ref,
    AssistantKeyState state,
  ) {
    final l10n = AppLocalizations.of(context);
    if (!state.loaded) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text(l10n.assistant_key_loading),
          ],
        ),
      );
    }
    if (state.status is UiError) {
      final error = (state.status as UiError<ProviderKeyStatus>).error;
      return _ErrorCard(
        message: localizeAppError(l10n, error),
        onRetry: ref.read(assistantKeyViewModelProvider.notifier).load,
      );
    }
    if (!state.isOwner) {
      // غير المالك: حالة مصممة (مرآة `null` في بطاقة الويب).
      return _OwnerOnlyCard();
    }
    return _KeyForm(state: state);
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return SingleChildScrollView(
      padding: const EdgeInsetsDirectional.all(24),
      child: Column(
        children: [
          Icon(Icons.cloud_off_outlined, size: 36, color: colors.primary),
          const SizedBox(height: 16),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          AppButton(label: l10n.common_retry, onPressed: onRetry),
        ],
      ),
    );
  }
}

class _OwnerOnlyCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return SingleChildScrollView(
      padding: const EdgeInsetsDirectional.fromSTEB(24, 32, 24, 32),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: colors.soft,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.lock_outlined, size: 36, color: colors.primary),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.common_no_permission,
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _KeyForm extends ConsumerStatefulWidget {
  const _KeyForm({required this.state});

  final AssistantKeyState state;

  @override
  ConsumerState<_KeyForm> createState() => _KeyFormState();
}

class _KeyFormState extends ConsumerState<_KeyForm> {
  final _modelController = TextEditingController();
  final _baseUrlController = TextEditingController();
  final _keyController = TextEditingController();
  int _lastClearKeyNonce = 0;
  String _lastProviderWire = '';

  @override
  void initState() {
    super.initState();
    _lastProviderWire = widget.state.provider.wireValue;
    _modelController.text = widget.state.model;
    _baseUrlController.text = widget.state.baseUrl;
    _keyController.text = widget.state.keyValue;
  }

  @override
  void didUpdateWidget(covariant _KeyForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state.provider.wireValue != _lastProviderWire) {
      _lastProviderWire = widget.state.provider.wireValue;
      // تغيير المزوّد يبدّل تلميح النموذج الافتراضي — القيمة
      // المكتوبة تبقى كما هي (الويب لا يمسحها).
    }
    if (widget.state.clearKeyNonce != _lastClearKeyNonce) {
      _lastClearKeyNonce = widget.state.clearKeyNonce;
      _keyController.clear();
    }
  }

  @override
  void dispose() {
    _modelController.dispose();
    _baseUrlController.dispose();
    _keyController.dispose();
    super.dispose();
  }

  AssistantKeyViewModel get _viewModel =>
      ref.read(assistantKeyViewModelProvider.notifier);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final state = widget.state;
    final keyStatus = state.keyStatus;
    final defaultModel = providerDefaultModels[state.provider];
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsetsDirectional.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.assistant_key_intro),
          const SizedBox(height: 16),
          // بطاقة الحالة: محفوظ؟ + المزوّد + النموذج + التاريخ.
          Container(
            width: double.infinity,
            padding: const EdgeInsetsDirectional.all(12),
            decoration: BoxDecoration(
              color: colors.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${l10n.assistant_key_status_label}: '
                  '${keyStatus?.isSet == true ? l10n.assistant_key_status_set : l10n.assistant_key_status_unset}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (keyStatus?.isSet == true) ...[
                  if (keyStatus?.provider != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      _providerLabel(l10n, keyStatus!.provider!),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                  if (keyStatus?.model != null &&
                      keyStatus!.model!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(keyStatus.model!, style: theme.textTheme.bodyMedium),
                  ],
                  if (keyStatus?.updatedAt != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      l10n.assistant_key_saved_at(
                        _savedDate(l10n, keyStatus!.updatedAt!),
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          // الديمو قراءة فقط (0081 — مرآة `AssistantKeyCard.tsx`):
          // ملاحظة معلوماتية بعد بطاقة الحالة، قبل النموذج — والقفل
          // الحقيقي خادمي في المهاجرة.
          if (state.isDemo) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsetsDirectional.all(12),
              decoration: BoxDecoration(
                color: colors.soft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                l10n.settings_demo_integrations_locked,
                style: theme.textTheme.bodyMedium,
              ),
            ),
            const SizedBox(height: 16),
          ],
          Text(
            l10n.assistant_key_provider_label,
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<AssistantProviderId>(
            value: state.provider,
            isExpanded: true,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            items: [
              for (final provider in AssistantProviderId.values)
                DropdownMenuItem(
                  value: provider,
                  child: Text(_providerLabel(l10n, provider.wireValue)),
                ),
            ],
            onChanged: (state.saving || state.isDemo)
                ? null
                : (provider) {
                    if (provider != null) _viewModel.setProvider(provider);
                  },
          ),
          const SizedBox(height: 16),
          AppTextField(
            label: l10n.assistant_key_model_label,
            controller: _modelController,
            hint: defaultModel != null
                ? l10n.assistant_key_model_hint(defaultModel)
                : l10n.assistant_key_model_required_hint,
            onChanged: _viewModel.setModel,
            enabled: !state.isDemo,
          ),
          if (state.provider == AssistantProviderId.openaiCompatible) ...[
            const SizedBox(height: 16),
            AppTextField(
              label: l10n.assistant_key_base_url_label,
              controller: _baseUrlController,
              hint: 'https://',
              keyboardType: TextInputType.url,
              onChanged: _viewModel.setBaseUrl,
              enabled: !state.isDemo,
            ),
          ],
          const SizedBox(height: 16),
          AppTextField(
            label: l10n.assistant_key_value_label,
            controller: _keyController,
            hint: 'sk-…',
            obscureText: true,
            onChanged: _viewModel.setKeyValue,
            enabled: !state.isDemo,
          ),
          const SizedBox(height: 8),
          Text(
            l10n.assistant_key_write_only_note,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.muted,
            ),
          ),
          if (state.errorKey != null) ...[
            const SizedBox(height: 12),
            Text(
              localizeErrorKey(l10n, state.errorKey!),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.badText,
              ),
            ),
          ],
          if (state.messageKey != null) ...[
            const SizedBox(height: 12),
            Text(
              _messageText(l10n, state.messageKey!),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.okText,
              ),
            ),
          ],
          const SizedBox(height: 16),
          AppButton(
            label: state.saving
                ? l10n.assistant_key_saving
                : l10n.assistant_key_save,
            onPressed:
                (state.saving ||
                        state.keyValue.trim().isEmpty ||
                        state.isDemo)
                    ? null
                    : _viewModel.save,
            loading: state.saving,
            full: true,
          ),
          if (keyStatus?.isSet == true) ...[
            const SizedBox(height: 12),
            AppButton(
              label: state.confirmRemove
                  ? l10n.assistant_key_remove_confirm
                  : l10n.assistant_key_remove,
              variant: AppButtonVariant.danger,
              onPressed: (state.removing || state.isDemo)
                  ? null
                  : _viewModel.remove,
              loading: state.removing,
              full: true,
            ),
          ],
        ],
      ),
    );
  }

  String _providerLabel(AppLocalizations l10n, String wireValue) {
    return switch (wireValue) {
      'openai' => l10n.assistant_key_provider_openai,
      'anthropic' => l10n.assistant_key_provider_anthropic,
      'gemini' => l10n.assistant_key_provider_gemini,
      'openai_compatible' => l10n.assistant_key_provider_compatible,
      _ => wireValue,
    };
  }

  String _messageText(AppLocalizations l10n, String key) {
    return switch (key) {
      'assistant_key_saved_msg' => l10n.assistant_key_saved_msg,
      'assistant_key_removed_msg' => l10n.assistant_key_removed_msg,
      _ => '',
    };
  }

  /// تاريخ الحفظ — يُبنى يدويًا من مفاتيح `format_day_*` /
  /// `format_month_*` (درس F2-T6)؛ والنص الخام يمر كما هو عند
  /// فشل التحليل (لا خطأ خام في الواجهة — التاريخ نفسه بيانات).
  String _savedDate(AppLocalizations l10n, String raw) {
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return raw;
    return formatFullDate(l10n, parsed);
  }
}
