// شيتا إدارة روابط البوابة جهة المدرس (D2/D4/D5) — مرآة
// PortalLinkSheet.tsx + StudentPortalLinkSheet.tsx. التوليد إضافي
// (لا يُبطل قائمًا)، والرمز الخام يظهر مرة واحدة بعد التوليد فقط.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/supabase_service.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/features/portal/domain/portal_helpers.dart';
import 'package:mister/features/portal/domain/token_lifecycle.dart';
import 'package:mister/features/portal/ui/portal_link_sheet_view_model.dart';
import 'package:mister/features/portal/ui/portal_link_widgets.dart';
import 'package:mister/features/students/domain/models/student.dart';
import 'package:mister/l10n/app_localizations.dart';

/// فتح شيت رابط بوابة ولي الأمر لطالب (من ملف الطالب كما في الويب).
Future<void> showGuardianLinkSheet(BuildContext context, Student student) =>
    showAppSheet(
      context,
      child: GuardianLinkSheetView(student: student),
    );

/// فتح شيت رابط بوابة الطالب (من ملف الطالب كما في الويب).
Future<void> showStudentLinkSheet(BuildContext context, Student student) =>
    showAppSheet(
      context,
      child: StudentLinkSheetView(student: student),
    );

class GuardianLinkSheetView extends ConsumerWidget {
  const GuardianLinkSheetView({required this.student, super.key});

  final Student student;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final arg = (teacherId: student.teacherId, studentId: student.id);
    return _PortalLinkSheetBody(
      student: student,
      role: PortalAccountRole.guardian,
      state: ref.watch(guardianLinkSheetViewModelProvider(arg)),
      vm: ref.read(guardianLinkSheetViewModelProvider(arg).notifier),
    );
  }
}

class StudentLinkSheetView extends ConsumerWidget {
  const StudentLinkSheetView({required this.student, super.key});

  final Student student;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final arg = (teacherId: student.teacherId, studentId: student.id);
    return _PortalLinkSheetBody(
      student: student,
      role: PortalAccountRole.student,
      state: ref.watch(studentLinkSheetViewModelProvider(arg)),
      vm: ref.read(studentLinkSheetViewModelProvider(arg).notifier),
    );
  }
}

class _PortalLinkSheetBody extends ConsumerWidget {
  const _PortalLinkSheetBody({
    required this.student,
    required this.role,
    required this.state,
    required this.vm,
  });

  final Student student;
  final PortalAccountRole role;
  final PortalLinkSheetState state;
  final PortalLinkSheetViewModelBase vm;

  bool get _isGuardian => role == PortalAccountRole.guardian;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final origin = AppConfig.webOrigin;
    final hasOrigin = origin.isNotEmpty;

    // توستات الأحداث (إلغاء/حساب/جلسات) — مرة لكل حدث.
    ref.listen(
      _isGuardian
          ? guardianLinkSheetViewModelProvider(
              (teacherId: student.teacherId, studentId: student.id),
            )
          : studentLinkSheetViewModelProvider(
              (teacherId: student.teacherId, studentId: student.id),
            ),
      (previous, next) {
        if (previous == null) return;
        if (next.revokeErrorTick != previous.revokeErrorTick) {
          showAppToast(
            context,
            _isGuardian
                ? l10n.portal_sheet_revoke_error_toast
                : l10n.student_portal_link_revoke_error_toast,
          );
        }
        if (next.accountErrorTick != previous.accountErrorTick) {
          showAppToast(context, l10n.portal_account_error_generic);
        }
        if (next.sessionsRevokedTick != previous.sessionsRevokedTick) {
          showAppSuccessToast(
            context,
            l10n.portal_account_sessions_revoked_toast,
          );
        }
      },
    );

    final guardian = effectiveGuardian(
      guardianName: student.guardianName,
      guardianPhone: student.guardianPhone,
      studentPhone: student.phone,
      fallbackName: l10n.portal_api_guardian_fallback(
        student.name.trim().split(RegExp(r'\s+')).first,
      ),
    );
    final freshLink = state.freshRawToken == null || !hasOrigin
        ? null
        : _isGuardian
            ? buildPortalLink(origin, student.id, state.freshRawToken!)
            : buildStudentPortalLink(origin, state.freshRawToken!);
    final freshWaUrl = freshLink == null
        ? null
        : _isGuardian
            ? waUrlWithMessage(
                guardian.phone,
                l10n.portal_api_portal_link_wa(
                  '${state.freshDays}',
                  guardian.name,
                  freshLink,
                  student.name,
                ),
              )
            : waUrlWithMessage(
                student.phone?.trim().isNotEmpty == true
                    ? student.phone
                    : student.guardianPhone,
                l10n.student_portal_api_student_link_wa(
                  '${state.freshDays}',
                  freshLink,
                  student.name,
                ),
              );
    final credentialsWaUrl = state.justSetUsername == null ||
            state.justSetPassword == null ||
            !hasOrigin
        ? null
        : waUrlWithMessage(
            _isGuardian
                ? guardian.phone
                : (student.phone?.trim().isNotEmpty == true
                    ? student.phone
                    : student.guardianPhone),
            _isGuardian
                ? l10n.portal_api_credentials_wa_guardian(
                    state.justSetPassword!,
                    '$origin/portal',
                    state.justSetUsername!,
                  )
                : l10n.portal_api_credentials_wa_student(
                    state.justSetPassword!,
                    '$origin/student-portal',
                    state.justSetUsername!,
                  ),
          );

    return AppSheetScaffold(
      title: _isGuardian
          ? l10n.portal_sheet_title(student.name)
          : l10n.student_portal_link_sheet_title(student.name),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_isGuardian) ...[
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${l10n.portal_sheet_guardian_label} ',
                  style: TextStyle(color: colors.muted, fontSize: 13.5),
                ),
                Text(
                  guardian.name,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (guardian.phone != null) ...[
                  Text(
                    ' · ',
                    style: TextStyle(color: colors.muted, fontSize: 13.5),
                  ),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      guardian.phone!,
                      style: TextStyle(color: colors.muted, fontSize: 13.5),
                    ),
                  ),
                ],
              ],
            ),
            Text(
              l10n.portal_sheet_validity_note('${state.ttlDays}'),
              style: TextStyle(
                color: colors.muted,
                fontSize: 13.5,
                height: 1.6,
              ),
            ),
          ] else
            Text(
              l10n.student_portal_link_intro('${state.ttlDays}'),
              style: TextStyle(
                color: colors.muted,
                fontSize: 13.5,
                height: 1.6,
              ),
            ),
          const SizedBox(height: 12),
          if (state.hasPasswordAccount)
            PasswordSetCard(
              title: _isGuardian
                  ? l10n.portal_sheet_password_set_title
                  : l10n.student_portal_link_password_set_title,
              body: _isGuardian
                  ? l10n.portal_sheet_password_set_body
                  : l10n.student_portal_link_password_set_body,
            )
          else ...[
            LinkDurationField(
              value: state.ttlDays,
              onChanged: vm.setTtlDays,
            ),
            if (_isGuardian && guardian.phone == null)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.warnSoft,
                  border: Border.all(color: colors.warn.withValues(alpha: 0.4)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.warning_amber_outlined,
                      size: 20,
                      color: colors.warnText,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.portal_sheet_no_phone_warning,
                        style: const TextStyle(fontSize: 13.5, height: 1.6),
                      ),
                    ),
                  ],
                ),
              ),
            if (!hasOrigin)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.soft,
                  border: Border.all(color: colors.border),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  l10n.portal_sheet_no_origin,
                  style: TextStyle(
                    color: colors.muted,
                    fontSize: 13.5,
                    height: 1.6,
                  ),
                ),
              ),
            if (freshLink != null)
              FreshLinkCard(
                title: _isGuardian
                    ? l10n.portal_sheet_fresh_title
                    : l10n.student_portal_link_fresh_title,
                link: freshLink,
                copyLabel: _isGuardian
                    ? l10n.portal_sheet_copy_link
                    : l10n.student_portal_link_copy,
                copiedLabel: _isGuardian
                    ? l10n.portal_sheet_copied
                    : l10n.student_portal_link_copied,
                note: _isGuardian
                    ? l10n.portal_sheet_fresh_note
                    : l10n.student_portal_link_lost_note,
                whatsappUrl: freshWaUrl,
                whatsappLabel: _isGuardian
                    ? l10n.portal_sheet_send_whatsapp
                    : l10n.student_portal_link_send_wa,
              ),
            if (state.isOwner)
              AppButton(
                label: state.generating
                    ? (_isGuardian
                        ? l10n.portal_sheet_generating
                        : l10n.student_portal_link_generating)
                    : state.hasActiveToken
                        ? (_isGuardian
                            ? l10n.portal_sheet_regenerate_action
                            : l10n.student_portal_link_regenerate)
                        : (_isGuardian
                            ? l10n.portal_sheet_generate_action
                            : l10n.student_portal_link_generate),
                icon: state.hasActiveToken
                    ? Icons.refresh_outlined
                    : Icons.link_outlined,
                full: true,
                loading: state.generating,
                onPressed: state.generating ||
                        !hasOrigin ||
                        (_isGuardian && guardian.phone == null)
                    ? null
                    : vm.generate,
              )
            else
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.soft,
                  border: Border.all(color: colors.border),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _isGuardian
                      ? l10n.portal_sheet_owner_only_note
                      : l10n.student_portal_link_owner_only_note,
                  style: TextStyle(
                    color: colors.muted,
                    fontSize: 13.5,
                    height: 1.6,
                  ),
                ),
              ),
            if (state.generateError)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _isGuardian
                      ? l10n.portal_sheet_generate_error
                      : l10n.student_portal_link_generate_error,
                  style: TextStyle(color: colors.badText, fontSize: 13.5),
                ),
              ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              if (!_isGuardian) ...[
                Icon(Icons.school_outlined, size: 20, color: colors.primary),
                const SizedBox(width: 8),
              ],
              Text(
                _isGuardian
                    ? l10n.portal_sheet_tokens_title
                    : l10n.student_portal_link_list_title,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ],
          ),
          const SizedBox(height: 8),
          _tokensList(context, l10n),
          PortalAccountBlock(
            account: state.account,
            targetKnown: state.targetKnown,
            targetId: state.targetId,
            usernameHint: _isGuardian ? guardian.phone : student.publicCode,
            saving: state.accountSaving,
            justSetUsername: state.justSetUsername,
            justSetPassword: state.justSetPassword,
            whatsappUrl: credentialsWaUrl,
            lastLoginLine: state.account?.lastLoginAt != null
                ? l10n.portal_account_last_login(
                    formatDateTime(l10n, state.account!.lastLoginAt!),
                  )
                : l10n.portal_account_never_logged_in,
            onSetPassword: vm.setPassword,
            onToggleActive: vm.toggleAccountActive,
            onRevokeSessions: vm.revokeSessions,
            onPasswordEdited: vm.clearJustSet,
          ),
        ],
      ),
    );
  }

  Widget _tokensList(BuildContext context, AppLocalizations l10n) {
    final colors = context.appColors;
    return switch (state.tokens) {
      UiInitial<List<PortalTokenRow>>() ||
      UiLoading<List<PortalTokenRow>>() =>
        Text(
          _isGuardian
              ? l10n.portal_sheet_loading_tokens
              : l10n.student_portal_link_loading,
          style: TextStyle(color: colors.muted, fontSize: 13.5),
        ),
      UiError<List<PortalTokenRow>>() => Text(
          _isGuardian
              ? l10n.portal_sheet_tokens_error
              : l10n.student_portal_link_load_error,
          style: TextStyle(color: colors.badText, fontSize: 13.5),
        ),
      UiData<List<PortalTokenRow>>(:final value) => value.isEmpty
          ? Text(
              _isGuardian
                  ? l10n.portal_sheet_no_tokens
                  : l10n.student_portal_link_empty,
              style: TextStyle(color: colors.muted, fontSize: 13.5),
            )
          : Column(
              children: [
                for (final token in state.showAllTokens
                    ? value
                    : value.take(tokenRowsPreviewCount))
                  PortalTokenRowWidget(
                    token: token,
                    revoking: state.revoking,
                    onRevoke: () => vm.revoke(token.id),
                    texts: _rowTexts(l10n, token),
                  ),
                if (!state.showAllTokens &&
                    value.length > tokenRowsPreviewCount)
                  AppButton(
                    label: _isGuardian
                        ? l10n.portal_sheet_show_more_tokens(
                            '${value.length - tokenRowsPreviewCount}',
                          )
                        : l10n.student_portal_link_show_more_tokens(
                            '${value.length - tokenRowsPreviewCount}',
                          ),
                    variant: AppButtonVariant.ghost,
                    full: true,
                    onPressed: vm.showAllTokens,
                  ),
              ],
            ),
    };
  }

  TokenRowTexts _rowTexts(AppLocalizations l10n, PortalTokenRow token) {
    final status = token.status();
    final saneExpires = displayExpiresAt(token);
    final created = formatDateTime(l10n, token.createdAt);
    if (_isGuardian) {
      return TokenRowTexts(
        statusLabel: switch (status) {
          TokenStatus.active => l10n.portal_sheet_status_active,
          TokenStatus.expired => l10n.portal_sheet_status_expired,
          TokenStatus.revoked => l10n.portal_sheet_status_revoked,
        },
        createdLine: saneExpires != null
            ? l10n.portal_sheet_created_line(
                created,
                formatDateTime(l10n, saneExpires),
              )
            : l10n.portal_sheet_created_only_line(created),
        lastUsedLine: l10n.portal_sheet_last_used(
          token.lastUsedAt != null
              ? formatDateTime(l10n, token.lastUsedAt!)
              : l10n.portal_sheet_never_opened,
        ),
        revokedLine: (date) =>
            l10n.portal_sheet_revoked_line(formatDateTime(l10n, date)),
        revokeConfirm: l10n.portal_sheet_revoke_confirm,
        revokeAction: l10n.portal_sheet_revoke_action,
      );
    }
    return TokenRowTexts(
      statusLabel: switch (status) {
        TokenStatus.active => l10n.student_portal_link_status_active,
        TokenStatus.expired => l10n.student_portal_link_status_expired,
        TokenStatus.revoked => l10n.student_portal_link_status_revoked,
      },
      createdLine: saneExpires != null
          ? l10n.student_portal_link_created_line(
              created,
              formatDateTime(l10n, saneExpires),
            )
          : l10n.student_portal_link_created_only_line(created),
      lastUsedLine: l10n.student_portal_link_last_used_line(
        token.lastUsedAt != null
            ? formatDateTime(l10n, token.lastUsedAt!)
            : l10n.student_portal_link_never_used,
      ),
      revokedLine: (date) =>
          l10n.student_portal_link_revoked_line(formatDateTime(l10n, date)),
      revokeConfirm: l10n.student_portal_link_revoke_confirm,
      revokeAction: l10n.student_portal_link_revoke_action,
    );
  }
}
