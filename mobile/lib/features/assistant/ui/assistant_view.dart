import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/features/assistant/data/assistant_error_mapper.dart';
import 'package:mister/features/assistant/domain/models/assistant_chat.dart';
import 'package:mister/features/assistant/domain/models/assistant_permissions.dart';
import 'package:mister/features/assistant/domain/models/assistant_reply.dart';
import 'package:mister/features/assistant/domain/models/assistant_status.dart';
import 'package:mister/features/assistant/ui/assistant_proposal_view.dart';
import 'package:mister/features/assistant/ui/assistant_quick_actions_view.dart';
import 'package:mister/features/assistant/ui/assistant_read_view.dart';
import 'package:mister/features/assistant/ui/assistant_view_model.dart';
import 'package:mister/features/new_features/ui/feature_intro_view.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شات المساعد النظيف (F3-T2 — عقود v3.1 §9-1) — يستبدل سطح
/// «مطفأ حاليًا» من F2-T3.
///
/// عمود محادثة واحد زي ChatGPT — فقاعات بسيطة، خانة كتابة مثبّتة
/// تحت، بلا بانلز وبلا سكة جانبية (توجيه مالك 2026-11-29 ~16:18).
/// محتويات السكة في الويب (سطر مصدر المفتاح + سطر الوضع الحتمي +
/// سطر الاستخدام) في شريط حالة مدمج تحت شريط التطبيق، والمصفوفة
/// في ورقة تفاصيل من زر المعلومات — قرار تصميم T2 (انظر الجولة
/// التانية بند 14 في `F3-T1-READING.md`).
class AssistantView extends ConsumerStatefulWidget {
  const AssistantView({super.key});

  @override
  ConsumerState<AssistantView> createState() => _AssistantViewState();
}

class _AssistantViewState extends ConsumerState<AssistantView> {
  final _scrollController = ScrollController();
  final _composerController = TextEditingController();
  bool _jumped = false;
  int _pinnedMessageCount = 0;
  bool _pinnedBusy = false;
  int _lastPrefillNonce = 0;
  bool _pickerOpen = false;

  @override
  void dispose() {
    _scrollController.dispose();
    _composerController.dispose();
    super.dispose();
  }

  AssistantChatViewModel get _viewModel =>
      ref.read(assistantChatViewModelProvider.notifier);

  void _send() {
    final text = _composerController.text;
    if (text.trim().isEmpty) return;
    _composerController.clear();
    // إعادة بناء زر الإرسال فورًا (المدخل صار فارغًا).
    setState(() {});
    _viewModel.send(text);
  }

  /// التثبيت على أحدث رسالة (3A-949): أول قفز فوري ثم تمرير
  /// ناعم مع كل رسالة/تغيّر شغل.
  void _pinToBottom() {
    if (!_scrollController.hasClients) return;
    final max = _scrollController.position.maxScrollExtent;
    if (!_jumped) {
      _jumped = true;
      _scrollController.jumpTo(max);
    } else {
      _scrollController.animateTo(
        max,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _openMatrixSheet() async {
    final state = ref.read(assistantChatViewModelProvider);
    await showAppSheet<void>(
      context,
      child: AppSheetScaffold(
        title: AppLocalizations.of(context).assistant_matrix_title,
        child: _MatrixSheetContent(
          permissions: state.permissions,
          deterministic: state.statusValue?.plannerMode ==
              AssistantPlannerMode.deterministic,
        ),
      ),
    );
  }

  Future<void> _openGroupPicker() async {
    if (_pickerOpen) return;
    _pickerOpen = true;
    final l10n = AppLocalizations.of(context);
    await showAppSheet<void>(
      context,
      child: AppSheetScaffold(
        title: l10n.assistant_quick_pick_group,
        child: Consumer(
          builder: (context, ref, _) {
            final state = ref.watch(assistantChatViewModelProvider);
            if (state.groupsLoading) {
              return const Padding(
                padding: EdgeInsetsDirectional.all(24),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (state.groups.isEmpty) {
              return Padding(
                padding: const EdgeInsetsDirectional.all(24),
                child: Text(l10n.assistant_quick_no_groups),
              );
            }
            final kind = state.pickerKind;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final group in state.groups)
                  ListTile(
                    title: Text(group.name),
                    onTap: () {
                      final templated = switch (kind) {
                        QuickPickerKind.homework =>
                          l10n.assistant_quick_homework_text(
                            group.name,
                          ),
                        QuickPickerKind.sessions =>
                          l10n.assistant_quick_sessions_text(
                            group.name,
                          ),
                        QuickPickerKind.generate =>
                          l10n.assistant_quick_generate_text(
                            group.name,
                          ),
                        null => '',
                      };
                      _viewModel.pickGroup(group, templated);
                      Navigator.of(context).pop();
                    },
                  ),
              ],
            );
          },
        ),
      ),
    );
    _pickerOpen = false;
    _viewModel.closePicker();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(assistantChatViewModelProvider);
    final l10n = AppLocalizations.of(context);

    // التعبئة المسبقة: نص جديد من الفيوموديل ← صندوق الكتابة.
    ref.listen(assistantChatViewModelProvider, (prev, next) {
      if (next.prefillNonce != _lastPrefillNonce && next.prefill != null) {
        _lastPrefillNonce = next.prefillNonce;
        _composerController.text = next.prefill!;
        _composerController.selection = TextSelection.fromPosition(
          TextPosition(offset: _composerController.text.length),
        );
        setState(() {});
      }
      if (next.pickerKind != null && prev?.pickerKind == null) {
        _openGroupPicker();
      }
    });

    // التثبيت بعد كل رسالة جديدة/تغيّر شغل.
    if (state.messages.length != _pinnedMessageCount ||
        state.busy != _pinnedBusy) {
      _pinnedMessageCount = state.messages.length;
      _pinnedBusy = state.busy;
      WidgetsBinding.instance.addPostFrameCallback((_) => _pinToBottom());
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.assistant_title),
        actions: [
          if (state.statusValue != null)
            IconButton(
              icon: const Icon(Icons.info_outlined),
              tooltip: l10n.assistant_matrix_title,
              onPressed: _openMatrixSheet,
            ),
        ],
      ),
      body: Column(
        children: [
          if (state.statusValue != null) _StatusStrip(state: state),
          Expanded(child: _body(context, state)),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, AssistantChatState state) {
    final l10n = AppLocalizations.of(context);
    return switch (state.status) {
      UiLoading() => _StatusCard(
          icon: Icons.smart_toy_outlined,
          title: l10n.assistant_loading_status,
          body: null,
          loading: true,
        ),
      UiError(error: final error) => _statusErrorCard(context, error),
      UiData(value: final status) => _readyBody(context, state, status),
      UiInitial() => _StatusCard(
          icon: Icons.smart_toy_outlined,
          title: l10n.assistant_loading_status,
          body: null,
          loading: true,
        ),
    };
  }

  /// بطاقة حالة من خطأ استعلام الحالة — مرآة `statusErrorKind`.
  Widget _statusErrorCard(BuildContext context, AppError error) {
    final l10n = AppLocalizations.of(context);
    return switch (statusErrorKind(error)) {
      AssistantStatusErrorKind.disabled => _StatusCard(
          icon: Icons.smart_toy_outlined,
          title: l10n.assistant_disabled_title,
          body: l10n.assistant_disabled_body,
        ),
      AssistantStatusErrorKind.session => _StatusCard(
          icon: Icons.login_outlined,
          title: localizeAppError(l10n, error),
          body: null,
          actionLabel: l10n.assistant_err_session_cta,
          onAction: () => context.push('/login'),
        ),
      AssistantStatusErrorKind.network ||
      AssistantStatusErrorKind.service =>
        _StatusCard(
          icon: Icons.cloud_off_outlined,
          title: localizeAppError(l10n, error),
          body: null,
          actionLabel: l10n.common_retry,
          onAction: _viewModel.retryLoad,
        ),
    };
  }

  Widget _readyBody(
    BuildContext context,
    AssistantChatState state,
    AssistantStatus status,
  ) {
    final l10n = AppLocalizations.of(context);
    if (!status.enabled) {
      return _StatusCard(
        icon: Icons.smart_toy_outlined,
        title: l10n.assistant_disabled_title,
        body: l10n.assistant_disabled_body,
      );
    }
    // بطاقة «من غير مفتاح» اتشالت نهائيًا من جهة العميل (قرار
    // مالك 2026-12-01: كارت «أضف مفتاحك» ممنوع يظهر للعميل
    // أبدًا — مرآة الويب). بلا جاهزية محادثة تُعرض الشاشة بلا
    // ملّحن ولا إجراءات سريعة فقط.
    return _chat(context, state);
  }

  Widget _chat(BuildContext context, AssistantChatState state) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final isEmpty = state.messages.isEmpty;
    return Column(
      children: [
        // F3-T8 — بطاقة تعريف «ما الجديد» للمساعد الحتمي (مرآة
        // `FeatureIntro featureId="assistant-deterministic"` في الويب).
        const FeatureIntro(featureId: 'assistant-deterministic'),
        Expanded(
          child: isEmpty && state.chatReady
              ? ListView(
                  controller: _scrollController,
                  padding: const EdgeInsetsDirectional.all(16),
                  children: [
                    Text(l10n.assistant_intro),
                    const SizedBox(height: 16),
                    Text(
                      l10n.assistant_suggestions_title,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    AssistantQuickActionsCards(
                      enabled: !state.busy,
                      onSend: _viewModel.send,
                      onPrefill: _viewModel.prefill,
                      onOpenPicker: _viewModel.openPicker,
                    ),
                  ],
                )
              : ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsetsDirectional.all(16),
                  itemCount: state.messages.length,
                  itemBuilder: (context, index) {
                    final message = state.messages[index];
                    return Padding(
                      padding: const EdgeInsetsDirectional.only(bottom: 12),
                      child: _messageTile(context, state, message),
                    );
                  },
                ),
        ),
        if (!isEmpty && state.chatReady)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
            child: AssistantQuickActionsPills(
              enabled: !state.busy,
              onSend: _viewModel.send,
              onPrefill: _viewModel.prefill,
              onOpenPicker: _viewModel.openPicker,
            ),
          ),
        if (state.busy)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 4),
            child: Row(
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  l10n.assistant_sending,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                      ),
                ),
              ],
            ),
          ),
        if (state.chatReady) _composer(context, state),
      ],
    );
  }

  /// الخيارات السريعة تحت أحدث رد فقط وبلا شغل جارٍ (مرآة الويب).
  bool _showOptions(AssistantChatState state, ChatMessage message) {
    final options = switch (message) {
      ChatTextMessage(options: final o) => o,
      ChatReadMessage(options: final o) => o,
      _ => const <AssistantReplyOption>[],
    };
    return !state.busy &&
        options.isNotEmpty &&
        state.messages.isNotEmpty &&
        state.messages.last.id == message.id;
  }

  Widget _composer(BuildContext context, AssistantChatState state) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final hasText = _composerController.text.trim().isNotEmpty;
    return Container(
      padding: EdgeInsetsDirectional.fromSTEB(
        12,
        8,
        12,
        12 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: colors.card,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: _composerController,
              decoration: InputDecoration(
                hintText: l10n.assistant_input_placeholder,
                border: InputBorder.none,
              ),
              textInputAction: TextInputAction.send,
              maxLines: 5,
              minLines: 1,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _send(),
            ),
          ),
          const SizedBox(width: 8),
          if (state.busy)
            IconButton.filled(
              icon: const Icon(Icons.stop),
              tooltip: l10n.assistant_stop,
              style: IconButton.styleFrom(backgroundColor: colors.bad),
              onPressed: _viewModel.stopSending,
            )
          else
            IconButton.filled(
              icon: const Icon(Icons.send),
              tooltip: l10n.assistant_send,
              onPressed: hasText ? _send : null,
            ),
        ],
      ),
    );
  }

  Widget _messageTile(
    BuildContext context,
    AssistantChatState state,
    ChatMessage message,
  ) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    switch (message) {
      case ChatUserMessage(text: final text):
        return Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Container(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 12,
              vertical: 8,
            ),
            decoration: BoxDecoration(
              color: colors.soft,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(text, style: theme.textTheme.bodyMedium),
          ),
        );
      case ChatTextMessage():
        final text = message.text ?? assistantChatText(l10n, message);
        return Align(
          alignment: AlignmentDirectional.centerStart,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(text, style: theme.textTheme.bodyMedium),
              if (_showOptions(state, message))
                _ReplyOptions(
                  options: message.options,
                  onPick: _viewModel.send,
                ),
            ],
          ),
        );
      case ChatReadMessage(
          tool: final tool,
          result: final result,
          answerText: final answerText,
        ):
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsetsDirectional.all(12),
              decoration: BoxDecoration(
                color: colors.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.border),
              ),
              child: AssistantReadView(
                tool: tool,
                result: result,
                answerText: answerText,
              ),
            ),
            if (_showOptions(state, message))
              _ReplyOptions(
                options: message.options,
                onPick: _viewModel.send,
              ),
          ],
        );
      case ChatProposalMessage():
        return AssistantProposalCard(
          message: message,
          confirming: state.confirmingId == message.id,
          onConfirm: () => _viewModel.confirmProposal(message),
          onCancel: () => _viewModel.cancelProposal(message, stop: false),
          onStop: () => _viewModel.cancelProposal(message, stop: true),
        );
      case ChatErrorMessage(errorKey: final key):
        return Container(
          padding: const EdgeInsetsDirectional.all(12),
          decoration: BoxDecoration(
            color: colors.badSoft,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                localizeErrorKey(l10n, key),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.badText,
                ),
              ),
              if (key == 'assistant_err_session') ...[
                const SizedBox(height: 8),
                AppButton(
                  label: l10n.assistant_err_session_cta,
                  variant: AppButtonVariant.ghost,
                  onPressed: () => context.push('/login'),
                ),
              ],
            ],
          ),
        );
    }
  }
}

/// شريط حالة مدمج تحت شريط التطبيق: سطر الاستخدام (إن وُجد) +
/// سطر مصدر المفتاح أو الوضع الحتمي — بلا سكة جانبية.
class _StatusStrip extends StatelessWidget {
  const _StatusStrip({required this.state});

  final AssistantChatState state;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final status = state.statusValue;
    if (status == null) return const SizedBox.shrink();
    final lines = <String>[];
    final usage = state.aiUsage;
    if (usage != null) {
      lines.add(
        usage.limit == null
            ? l10n.assistant_ai_usage_unlimited(usage.used)
            : l10n.assistant_ai_usage_line(
                usage.used,
                usage.limit!,
              ),
      );
      if (usage.limit != null && usage.used >= usage.limit!) {
        lines.add(l10n.assistant_ai_usage_at_limit);
      }
    }
    if (status.plannerMode == AssistantPlannerMode.deterministic) {
      lines.add(l10n.assistant_mode_deterministic);
    } else if (status.keySource != null) {
      lines.add(
        '${l10n.assistant_key_source_label}: '
        '${status.keySource == AssistantKeySource.byok ? l10n.assistant_key_source_byok : l10n.assistant_key_source_platform}',
      );
    }
    if (lines.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: 16,
        vertical: 6,
      ),
      color: colors.soft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final line in lines)
            Text(
              line,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.muted,
                  ),
            ),
        ],
      ),
    );
  }
}

/// بطاقة حالة مصممة (تحميل/مطفأ/جلسة/شبكة/بلا مفتاح) — لا خطأ خام.
class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.icon,
    required this.title,
    required this.body,
    this.loading = false,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? body;
  final bool loading;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final theme = Theme.of(context);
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
            child: Icon(icon, size: 36, color: colors.primary),
          ),
          const SizedBox(height: 16),
          if (loading)
            const CircularProgressIndicator()
          else
            Text(
              title,
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
          if (loading) ...[
            const SizedBox(height: 12),
            Text(
              title,
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ] else if (body != null) ...[
            const SizedBox(height: 8),
            Text(
              body!,
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 16),
            AppButton(label: actionLabel!, onPressed: onAction),
          ],
        ],
      ),
    );
  }
}

/// محتوى ورقة المصفوفة: مجموعات reads + confirm بأسمائها،
/// ومجموعة direct مرآة الويب حرفيًا (عنوان + ملاحظة، بلا مدخلات).
class _MatrixSheetContent extends StatelessWidget {
  const _MatrixSheetContent({
    required this.permissions,
    required this.deterministic,
  });

  final AssistantPermissions? permissions;
  final bool deterministic;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    final permissions = this.permissions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(l10n.assistant_matrix_intro),
        const SizedBox(height: 12),
        if (deterministic) ...[
          Text(
            l10n.assistant_mode_deterministic,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.muted,
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (permissions == null ||
            (permissions.reads.isEmpty &&
                permissions.direct.isEmpty &&
                permissions.confirm.isEmpty))
          Text(l10n.assistant_matrix_empty)
        else ...[
          _MatrixGroup(
            title: l10n.assistant_matrix_reads,
            entries: permissions.reads,
          ),
          _MatrixGroup(
            title: l10n.assistant_matrix_direct,
            note: l10n.assistant_matrix_direct_note,
            entries: const [],
          ),
          _MatrixGroup(
            title: l10n.assistant_matrix_confirm,
            entries: permissions.confirm,
          ),
        ],
      ],
    );
  }
}

class _MatrixGroup extends StatelessWidget {
  const _MatrixGroup({
    required this.title,
    required this.entries,
    this.note,
  });

  final String title;
  final List<PermissionMatrixEntry> entries;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: theme.textTheme.titleSmall),
          if (note != null) ...[
            const SizedBox(height: 2),
            Text(
              note!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.muted,
              ),
            ),
          ],
          for (final entry in entries) ...[
            const SizedBox(height: 6),
            Text(
              entry.tool,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              entry.description,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.muted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// أزرار خيارات الرد السريعة — مرآة `ReplyOptions` في الويب:
/// حبوب مدوّرة متراكبة عموديًا؛ ضغط النشط يرسل رسالته في مسار
/// المحادثة نفسه، وغير الجاهز معطّل بشارة «قريبًا».
class _ReplyOptions extends StatelessWidget {
  const _ReplyOptions({required this.options, required this.onPick});

  final List<AssistantReplyOption> options;
  final void Function(String message) onPick;

  static const _icons = <String, IconData>{
    'unpaid_students': Icons.receipt_long_outlined,
    'absence_summary': Icons.event_busy_outlined,
    'collection_summary': Icons.account_balance_wallet_outlined,
    'homework_summary': Icons.menu_book_outlined,
    'sessions_overview': Icons.calendar_month_outlined,
    'generate_sessions': Icons.event_available_outlined,
    'add_student': Icons.person_add_outlined,
    'set_homework': Icons.check_box_outlined,
    'entity_search': Icons.search,
    'alert_status': Icons.notifications_active_outlined,
    'create_alert_rule': Icons.notifications_active_outlined,
    'create_reminder': Icons.notifications_outlined,
    'memory_list': Icons.menu_book_outlined,
    'memory_remember': Icons.menu_book_outlined,
    'memory_forget_last': Icons.menu_book_outlined,
    'remind_unpaid': Icons.notifications_outlined,
    'remind_absence': Icons.notifications_outlined,
    'remind_homework': Icons.notifications_outlined,
    'alert_rule': Icons.notifications_active_outlined,
    'entity_group_report': Icons.search,
    'entity_group_homework': Icons.menu_book_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final option in options)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 8),
              child: Material(
                color: colors.soft,
                borderRadius: BorderRadius.circular(999),
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: option.disabled || option.message == null
                      ? null
                      : () => onPick(option.message!),
                  child: Opacity(
                    opacity:
                        option.disabled || option.message == null ? 0.5 : 1,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_icons[option.id] != null) ...[
                            Icon(
                              _icons[option.id],
                              size: 15,
                              color: colors.primary,
                            ),
                            const SizedBox(width: 6),
                          ],
                          Flexible(
                            child: Text(
                              option.label,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ),
                          if (option.soon) ...[
                            const SizedBox(width: 6),
                            Icon(
                              Icons.schedule_outlined,
                              size: 12,
                              color: colors.muted,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              l10n.assistant_soon_badge,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: colors.muted),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
