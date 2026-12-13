import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_team.dart';
import 'package:mister/features/platform_admin/ui/admin_format.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_sections_view_model.dart';
import 'package:mister/features/platform_admin/ui/widgets/admin_panel_section.dart';
import 'package:mister/l10n/app_localizations.dart';

/// قسم فريق أدمن المنصة — مرآة `pages/TeamPage.tsx` في الويب
/// (0120): قائمة الأدمن الحاليين + منح الصفة لحساب قائم بالبريد +
/// سحبها بتأكيد مصمم. غياب 0120 يعرض «قريبًا» كأي قسم أدمن،
/// ونموذج المنح لا يظهر قبل ثبوت وجودها (حتى لا يعد فعلٌ مصيره
/// الرفض بينما القسم نفسه «قريبًا» — شرط الويب حرفيًا: يظهر في
/// التحميل والجاهز، ويختفي في «قريبًا» والخطأ).
class AdminTeamSection extends ConsumerWidget {
  const AdminTeamSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(platformAdminSectionsViewModelProvider).team;
    final vm = ref.read(platformAdminSectionsViewModelProvider.notifier);
    final showGrant = state.section == PanelSectionState.ready ||
        state.section == PanelSectionState.loading;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminPanelSection(
          title: l10n.platform_admin_nav_team,
          state: state.section,
          onRetry: vm.load,
          childBuilder: (context) {
            final team = state.value!;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.platform_admin_team_intro,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                if (team.isEmpty)
                  Text(
                    l10n.platform_admin_team_empty,
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                else
                  for (var i = 0; i < team.length; i++) ...[
                    if (i > 0) const SizedBox(height: 12),
                    _TeamMemberRow(
                      member: team[i],
                      totalAdmins: team.length,
                    ),
                  ],
                if (team.length == 1) ...[
                  const SizedBox(height: 12),
                  Text(
                    l10n.platform_admin_team_last_admin_hint,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            );
          },
        ),
        if (showGrant) ...[
          const SizedBox(height: 16),
          const _GrantAdminCard(),
        ],
      ],
    );
  }
}

class _TeamMemberRow extends ConsumerStatefulWidget {
  const _TeamMemberRow({required this.member, required this.totalAdmins});

  final PlatformAdminMember member;
  final int totalAdmins;

  @override
  ConsumerState<_TeamMemberRow> createState() => _TeamMemberRowState();
}

class _TeamMemberRowState extends ConsumerState<_TeamMemberRow> {
  bool _confirming = false;
  bool _busy = false;
  String? _error;

  Future<void> _revoke() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _confirming = false;
      _busy = true;
      _error = null;
    });
    final kind = await ref
        .read(platformAdminSectionsViewModelProvider.notifier)
        .revokeAdmin(widget.member.userId);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = switch (kind) {
        null => null,
        RevokeAdminErrorKind.lastAdmin =>
          l10n.platform_admin_team_revoke_last_error,
        RevokeAdminErrorKind.generic => l10n.platform_admin_action_error,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final member = widget.member;
    final revocable = canRevokeAdmin(widget.totalAdmins);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: member.email,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        if (member.isSelf)
                          TextSpan(
                            text: ' (${l10n.platform_admin_team_you_badge})',
                            style:
                                const TextStyle(fontWeight: FontWeight.w600),
                          ),
                      ],
                    ),
                    textDirection: TextDirection.ltr,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${l10n.platform_admin_team_granted_by}: '
                    '${member.grantedByEmail ?? l10n.platform_admin_team_granted_by_seed}'
                    ' · '
                    '${l10n.platform_admin_team_granted_at}: '
                    '${formatAdminDate(member.createdAt)}',
                    style: theme.textTheme.bodySmall,
                  ),
                  if (member.note != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      '${l10n.platform_admin_team_note_label}: ${member.note}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
              if (revocable)
                if (_confirming)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppButton(
                        label: l10n.platform_admin_confirm,
                        loading: _busy,
                        onPressed: _busy ? null : _revoke,
                      ),
                      const SizedBox(width: 8),
                      AppButton(
                        label: l10n.platform_admin_cancel,
                        variant: AppButtonVariant.ghost,
                        onPressed: _busy
                            ? null
                            : () => setState(() => _confirming = false),
                      ),
                    ],
                  )
                else
                  AppButton(
                    label: l10n.platform_admin_team_revoke,
                    variant: AppButtonVariant.ghost,
                    loading: _busy,
                    onPressed:
                        _busy ? null : () => setState(() => _confirming = true),
                  ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            FormError(message: _error!),
          ],
        ],
      ),
    );
  }
}

/// منح صفة أدمن لحساب مصادقة قائم (0120): بالبريد (أو المعرّف) +
/// ملاحظة اختيارية. أخطاء الخادم مصنّفة لرسائل مصممة (لا حساب /
/// أدمن أصلاً / عام) — لا خطأ خام أبدًا.
class _GrantAdminCard extends ConsumerStatefulWidget {
  const _GrantAdminCard();

  @override
  ConsumerState<_GrantAdminCard> createState() => _GrantAdminCardState();
}

class _GrantAdminCardState extends ConsumerState<_GrantAdminCard> {
  final _email = TextEditingController();
  final _note = TextEditingController();
  bool _done = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    if (_email.text.trim().isEmpty) {
      setState(() => _error = l10n.platform_admin_team_grant_not_found);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _done = false;
    });
    final kind = await ref
        .read(platformAdminSectionsViewModelProvider.notifier)
        .grantAdmin(emailOrUserId: _email.text, note: _note.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (kind == null) {
        _done = true;
        _email.clear();
        _note.clear();
      } else {
        _error = switch (kind) {
          GrantAdminErrorKind.alreadyAdmin =>
            l10n.platform_admin_team_grant_already,
          GrantAdminErrorKind.notFound =>
            l10n.platform_admin_team_grant_not_found,
          GrantAdminErrorKind.generic => l10n.platform_admin_action_error,
        };
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.platform_admin_team_grant_title,
            style: theme.textTheme.titleMedium,
          ),
          if (_done) ...[
            const SizedBox(height: 8),
            Text(
              l10n.platform_admin_team_grant_done,
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 12),
          Directionality(
            textDirection: TextDirection.ltr,
            child: AppTextField(
              label: l10n.platform_admin_team_grant_email_label,
              controller: _email,
              keyboardType: TextInputType.emailAddress,
            ),
          ),
          const SizedBox(height: 10),
          AppTextField(
            label: l10n.platform_admin_team_grant_note_label,
            controller: _note,
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            FormError(message: _error!),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppButton(
              label: l10n.platform_admin_team_grant_submit,
              loading: _busy,
              onPressed: _busy ? null : _submit,
            ),
          ),
        ],
      ),
    );
  }
}
