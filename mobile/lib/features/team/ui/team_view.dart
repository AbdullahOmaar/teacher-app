import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';
import 'package:mister/features/team/domain/models/team.dart';
import 'package:mister/features/team/ui/perm_chips.dart';
import 'package:mister/features/team/ui/team_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

/// شاشة إدارة الفريق (F3-T10 — عقود v3.6 §9-8).
///
/// مرآة `TeamPage.tsx` + `TeamSection.tsx`: مقدمة + سطر الحد +
/// بانر البلوغ + بطاقة دعوة بالبريد + المعلّقة + بطاقة إضافة
/// باليوزرنيم/التليفون + قائمة الأعضاء. الدخول من صف الإعدادات
/// (بلا صفحة «المزيد»)؛ والصفحة نفسها مالك فقط (`OwnerOnlyCard`
/// مرآة الويب — الصف في الإعدادات يظهر للجميع كما صف الصفحة
/// العامة، والقفل داخل الشاشة).
class TeamView extends ConsumerStatefulWidget {
  const TeamView({super.key});

  @override
  ConsumerState<TeamView> createState() => _TeamViewState();
}

class _TeamViewState extends ConsumerState<TeamView> {
  late final TextEditingController _emailController;
  late final TextEditingController _idController;

  /// آخر عدّاد مسح شوهِد لكل حقل — مسح الحقل بعد نجاح
  /// (نمط مزامنة المتحكمات في شاشة إدارة الصفحة العامة).
  int _seenEmailNonce = 0;
  int _seenIdNonce = 0;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController();
    _idController = TextEditingController();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _idController.dispose();
    super.dispose();
  }

  void _syncControllers(TeamState state) {
    if (state.clearEmailNonce != _seenEmailNonce) {
      _seenEmailNonce = state.clearEmailNonce;
      _emailController.clear();
    }
    if (state.clearIdNonce != _seenIdNonce) {
      _seenIdNonce = state.clearIdNonce;
      _idController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(teamViewModelProvider);
    final vm = ref.read(teamViewModelProvider.notifier);
    _syncControllers(state);

    if (!state.loaded) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.settings_section_team)),
        body: const LoadingState(),
      );
    }

    // فشل التحميل قبل تحديد الملكية (QA #187 — حاجب):
    // `currentWorkspace()` قد يرمي في أول تحميل (بلا مدرّس نشط
    // داخل نافذة 45ث / فشل شبكة) و`isOwner` يبقى false — فالخطأ
    // يُعرض قبل بوابة المالك، مع إعادة المحاولة.
    if (state.status case UiError(error: final e)) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.settings_section_team)),
        body: Center(
          child: ErrorState(
            message: localizeAppError(l10n, e),
            onRetry: vm.load,
          ),
        ),
      );
    }

    if (!state.isOwner) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.settings_section_team)),
        body: Center(
          child: EmptyState(
            icon: Icons.lock_outline,
            title: l10n.settings_team_owner_only_title,
            hint: l10n.settings_team_owner_only_body,
          ),
        ),
      );
    }

    return switch (state.status) {
      UiInitial() => Scaffold(
          appBar: AppBar(title: Text(l10n.settings_section_team)),
          body: const LoadingState(),
        ),
      UiLoading() => Scaffold(
          appBar: AppBar(title: Text(l10n.settings_section_team)),
          body: const LoadingState(),
        ),
      UiError(error: final e) => Scaffold(
          // لا يُوصَل إليه — الخطأ يُعرض أعلاه قبل بوابة المالك
          // (QA #187)؛ يُبقَى لاكتمال الـswitch.
          appBar: AppBar(title: Text(l10n.settings_section_team)),
          body: Center(
            child: ErrorState(
              message: localizeAppError(l10n, e),
              onRetry: vm.load,
            ),
          ),
        ),
      UiData(value: final data) => _buildLoaded(context, state, vm, data),
    };
  }

  Widget _buildLoaded(
    BuildContext context,
    TeamState state,
    TeamViewModel vm,
    TeamData data,
  ) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final limits = data.limits;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settings_section_team)),
      body: SingleChildScrollView(
        // إجباري على أندرويد: سلوك أندرويد الافتراضي لا يمطّ
        // المحتوى عند الشد لتحت (مرجع المالك — خطة الفجوات §٧).
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.settings_team_intro,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: colors.muted),
            ),
            const SizedBox(height: 12),
            if (limits != null && limits.limit != null) ...[
              Text(
                // ترتيب معاملات gen-l10n أبجدي (`limit` ثم `used`)
                // — لا ترتيب الظهور في نص ARB.
                l10n.settings_team_limit_line(limits.limit!, limits.used),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
            ],
            if (limits?.atLimit == true) ...[
              _LimitReachedBanner(limit: limits!.limit ?? 0),
              const SizedBox(height: 12),
            ],
            _EmailInviteCard(state: state, vm: vm, emailController: _emailController),
            const SizedBox(height: 16),
            if (data.pending.isNotEmpty) ...[
              _SectionTitle(text: l10n.settings_pending_invites_title(data.pending.length)),
              const SizedBox(height: 8),
              for (final invite in data.pending) ...[
                _PendingInviteCard(invite: invite, state: state, vm: vm),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 8),
            ],
            _AddByIdCard(state: state, vm: vm, idController: _idController),
            const SizedBox(height: 16),
            _SectionTitle(text: l10n.settings_team_members_title),
            const SizedBox(height: 8),
            if (state.rowErrorKey != null) ...[
              Text(
                localizeErrorKey(l10n, state.rowErrorKey!),
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: colors.badText),
              ),
              const SizedBox(height: 8),
            ],
            if (data.members.isEmpty)
              Center(
                child: EmptyState(
                  icon: Icons.group_outlined,
                  title: l10n.settings_team_empty_title,
                  hint: l10n.settings_team_empty_hint,
                ),
              )
            else
              for (final member in data.members) ...[
                _MemberCard(member: member, state: state, vm: vm),
                const SizedBox(height: 8),
              ],
          ],
        ),
      ),
    );
  }

}

/// رسالة خطأ نموذج — `settings_team_limit_reached` لها بارامتر
/// `{limit}` فتُحلّ من الحدّ المحمّل؛ والباقي عبر خريطة الأخطاء
/// (الفحوصات الودودة + مفاتيح `auth_*`).
String _formErrorText(AppLocalizations l10n, TeamState state, String key) {
  if (key == 'settings_team_limit_reached') {
    return l10n.settings_team_limit_reached(
      state.data?.limits?.limit ?? 0,
    );
  }
  return localizeErrorKey(l10n, key);
}

/// رسالة نجاح نموذج — المفتاحان الوحيدان اللذان يضبطهما
/// الفيوموديل؛ والافتراضي دفاعي عبر خريطة الأخطاء.
String _formMessageText(AppLocalizations l10n, String key) => switch (key) {
      'settings_email_invite_created' => l10n.settings_email_invite_created,
      'settings_invite_added' => l10n.settings_invite_added,
      _ => localizeErrorKey(l10n, key),
    };

/// عنوان قسم صغير — مرآة تسميات أقسام `TeamSection.tsx`
/// (13.5px muted semibold).
class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Text(
      text,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: colors.muted,
          ),
    );
  }
}

/// بانر بلوغ الحدّ — مرآة `TeamSection.tsx` (حدّ تحذيري +
/// خلفية تحذيرية خفيفة + نص تحذيري).
class _LimitReachedBanner extends StatelessWidget {
  const _LimitReachedBanner({required this.limit});

  final int limit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.warnSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.warn.withValues(alpha: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_outlined, color: colors.warnText),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.settings_team_limit_reached(limit),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.warnText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// زر شبح صغير (48px، 13.5/600) — مرآة زر `ghost` في الويب
/// (بلون أساسي أو بلون خطأ لأزرار الإزالة/الإلغاء).
class _GhostAction extends StatelessWidget {
  const _GhostAction({
    required this.label,
    required this.onPressed,
    this.bad = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool bad;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 48),
        foregroundColor: bad ? colors.badText : colors.primary,
        // `textStyle` هنا لا يرث خط السمة — بلا `fontFamily`
        // يظهر النص توفو (□) رغم أن `Text` العادي يرثه.
        textStyle: const TextStyle(
          fontFamily: AppTheme.fontFamily,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Text(label),
    );
  }
}

/// شريحة عرض ثابتة (12px/600) — مرآة شرائح الصلاحيات
/// المفعّلة في قائمة المعلّقة (`TeamSection.tsx` — قراءة فقط).
class _StaticChip extends StatelessWidget {
  const _StaticChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: colors.soft,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.border),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: colors.text,
        ),
      ),
    );
  }
}

/// بطاقة دعوة بالبريد — مرآة بطاقة `emailInviteTitle` في الويب:
/// حقل بريد LTR + رابط `mailto:` عند صحة البريد + شرائح
/// الصلاحيات + رسالة + زر إرسال (معطّل عند بلوغ الحدّ).
class _EmailInviteCard extends StatelessWidget {
  const _EmailInviteCard({
    required this.state,
    required this.vm,
    required this.emailController,
  });

  final TeamState state;
  final TeamViewModel vm;
  final TextEditingController emailController;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    final atLimit = state.data?.limits?.atLimit == true;
    final normalized = normalizeInviteEmail(state.email);
    final emailValid = inviteEmailRe.hasMatch(normalized);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.mail_outlined, size: 20, color: colors.primary),
              const SizedBox(width: 8),
              Text(
                l10n.settings_email_invite_title,
                style: theme.textTheme.titleSmall,
              ),
            ],
          ),
          const SizedBox(height: 12),
          AppField(
            label: l10n.settings_assistant_email_label,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                onChanged: vm.setEmail,
                decoration: const InputDecoration(
                  hintText: 'assistant@example.com',
                ),
              ),
            ),
          ),
          if (emailValid) ...[
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: () => _openMailto(context, normalized),
              icon: const Icon(Icons.mail_outlined, size: 18),
              label: Text(l10n.settings_notify_by_email),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 48),
                foregroundColor: colors.primary,
                // `textStyle` هنا لا يرث خط السمة — بلا `fontFamily`
                // يظهر النص توفو (□) رغم أن `Text` العادي يرثه.
                textStyle: const TextStyle(
                  fontFamily: AppTheme.fontFamily,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            l10n.settings_assistant_perms_label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          TeamPermChips(
            value: state.emailPerms,
            onToggle: vm.toggleEmailPerm,
          ),
          if (state.emailMessageKey != null) ...[
            const SizedBox(height: 12),
            _FormMessage(
              text: _formMessageText(l10n, state.emailMessageKey!),
              ok: true,
            ),
          ],
          if (state.emailErrorKey != null) ...[
            const SizedBox(height: 12),
            _FormMessage(
              text: _formErrorText(l10n, state, state.emailErrorKey!),
              ok: false,
            ),
          ],
          const SizedBox(height: 12),
          AppButton(
            label: state.savingEmail
                ? l10n.settings_creating_invite
                : l10n.settings_send_invite,
            icon: Icons.send_outlined,
            onPressed:
                (state.savingEmail || atLimit) ? null : vm.inviteByEmail,
            loading: state.savingEmail,
            full: true,
          ),
        ],
      ),
    );
  }

  Future<void> _openMailto(BuildContext context, String email) async {
    final l10n = AppLocalizations.of(context);
    final uri = Uri(
      scheme: 'mailto',
      path: email,
      queryParameters: {
        'subject': l10n.settings_invite_email_subject,
        'body': l10n.settings_invite_email_body,
      },
    );
    final launched = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );
    if (!launched && context.mounted) {
      showAppToast(
        context,
        AppLocalizations.of(context).common_unexpected_error,
      );
    }
  }
}

/// بطاقة إضافة باليوزرنيم/التليفون — مرآة بطاقة `addByIdTitle`
/// في الويب (لا UUID خام في الواجهة أبدًا).
class _AddByIdCard extends StatelessWidget {
  const _AddByIdCard({
    required this.state,
    required this.vm,
    required this.idController,
  });

  final TeamState state;
  final TeamViewModel vm;
  final TextEditingController idController;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    final atLimit = state.data?.limits?.atLimit == true;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.key_outlined, size: 20, color: colors.primary),
              const SizedBox(width: 8),
              Text(
                l10n.settings_add_by_id_title,
                style: theme.textTheme.titleSmall,
              ),
            ],
          ),
          const SizedBox(height: 12),
          AppChipRow(
            children: [
              AppChip(
                label: l10n.settings_add_method_handle,
                selected: state.addMethod == TeamAddMethod.handle,
                onSelected: (_) => vm.setAddMethod(TeamAddMethod.handle),
              ),
              AppChip(
                label: l10n.settings_add_method_phone,
                selected: state.addMethod == TeamAddMethod.phone,
                onSelected: (_) => vm.setAddMethod(TeamAddMethod.phone),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AppField(
            label: state.addMethod == TeamAddMethod.phone
                ? l10n.settings_assistant_phone_label
                : l10n.settings_assistant_id_label,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                controller: idController,
                onChanged: vm.setAssistantId,
                keyboardType: state.addMethod == TeamAddMethod.phone
                    ? TextInputType.phone
                    : TextInputType.text,
                decoration: InputDecoration(
                  hintText: state.addMethod == TeamAddMethod.phone
                      ? '01xxxxxxxxx'
                      : l10n.settings_assistant_handle_placeholder,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            l10n.settings_assistant_perms_label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          TeamPermChips(
            value: state.idPerms,
            onToggle: vm.toggleIdPerm,
          ),
          if (state.idMessageKey != null) ...[
            const SizedBox(height: 12),
            _FormMessage(
              text: _formMessageText(l10n, state.idMessageKey!),
              ok: true,
            ),
          ],
          if (state.idErrorKey != null) ...[
            const SizedBox(height: 12),
            _FormMessage(
              text: _formErrorText(l10n, state, state.idErrorKey!),
              ok: false,
            ),
          ],
          const SizedBox(height: 12),
          AppButton(
            label: state.savingId
                ? l10n.settings_adding
                : l10n.settings_add_assistant,
            icon: Icons.person_add_outlined,
            onPressed: (state.savingId || atLimit) ? null : vm.inviteById,
            loading: state.savingId,
            full: true,
          ),
        ],
      ),
    );
  }

}

/// رسالة نموذج في صندوق ناعم — مرآة صندوق رسائل `TeamSection.tsx`.
class _FormMessage extends StatelessWidget {
  const _FormMessage({required this.text, required this.ok});

  final String text;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.soft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: ok ? colors.okText : colors.badText,
            ),
      ),
    );
  }
}

/// بطاقة دعوة معلّقة — مرآة `TeamSection.tsx`: البريد LTR +
/// شارة «معلّقة» + شرائح الصلاحيات المفعّلة فقط (قراءة) +
/// إلغاء بتأكيد خطوتين.
class _PendingInviteCard extends StatelessWidget {
  const _PendingInviteCard({
    required this.invite,
    required this.state,
    required this.vm,
  });

  final TeamMember invite;
  final TeamState state;
  final TeamViewModel vm;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final saving = state.savingMemberIds.contains(invite.id);
    final confirming = state.confirmCancelIds.contains(invite.id);
    final activePerms = <(String, String)>[
      if (invite.permissions.canTakeAttendance)
        ('can_take_attendance', l10n.auth_auth_perm_attendance),
      if (invite.permissions.canManageStudents)
        ('can_manage_students', l10n.auth_auth_perm_students),
      if (invite.permissions.canManageGroups)
        ('can_manage_groups', l10n.auth_auth_perm_groups),
      if (invite.permissions.canManageGrades)
        ('can_manage_grades', l10n.auth_auth_perm_grades),
    ];
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    invite.invitedEmail ?? '',
                    style: Theme.of(context).textTheme.titleSmall,
                    textAlign: TextAlign.start,
                  ),
                ),
              ),
              AppBadge(
                label: l10n.settings_pending_badge,
                tone: AppBadgeTone.primary,
              ),
            ],
          ),
          if (activePerms.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (_, label) in activePerms)
                  _StaticChip(label: label),
              ],
            ),
          ],
          const SizedBox(height: 8),
          if (confirming)
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: l10n.settings_confirm_cancel_invite,
                    variant: AppButtonVariant.danger,
                    onPressed: saving ? null : () => vm.cancelInvite(invite),
                    loading: saving,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton(
                    label: l10n.settings_undo,
                    variant: AppButtonVariant.ghost,
                    onPressed: () => vm.cancelCancelConfirm(invite.id),
                  ),
                ),
              ],
            )
          else
            _GhostAction(
              label: l10n.settings_cancel_invite,
              bad: true,
              onPressed: saving ? null : () => vm.cancelInvite(invite),
            ),
        ],
      ),
    );
  }
}

/// بطاقة عضو — مرآة `TeamSection.tsx`: الاسم من الدليل (وإلا
/// بريد الدعوة أو وسم «مساعد» — لا معرّف خام أبدًا) + شارة
/// الحالة + شرائح قابلة للتبديل (معطّلة عند
/// الإيقاف/الحفظ) + إيقاف/تفعيل + إزالة — كلها بتأكيد خطوتين
/// حيث يفرض الويب ذلك.
class _MemberCard extends StatelessWidget {
  const _MemberCard({
    required this.member,
    required this.state,
    required this.vm,
  });

  final TeamMember member;
  final TeamState state;
  final TeamViewModel vm;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final saving = state.savingMemberIds.contains(member.id);
    final suspended = member.status == MemberStatus.suspended;
    final directoryEntry = state.data?.directory[member.id];
    final directoryName = directoryEntry?.displayName?.trim();
    final displayName = (directoryName != null && directoryName.isNotEmpty)
        ? directoryName
        : (member.invitedEmail != null
            ? '${l10n.settings_member_assistant_prefix} ${member.invitedEmail}'
            : l10n.settings_member_assistant_prefix.replaceAll(' —', ''));
    final statusLabel = switch (member.status) {
      MemberStatus.active => l10n.settings_status_active,
      MemberStatus.invited => l10n.settings_status_invited,
      MemberStatus.suspended => l10n.settings_status_suspended,
    };
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(displayName, style: theme.textTheme.titleSmall),
                    if (directoryEntry?.handle != null)
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          '@${directoryEntry!.handle}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                  ],
                ),
              ),
              AppBadge(label: statusLabel, tone: AppBadgeTone.primary),
            ],
          ),
          const SizedBox(height: 8),
          TeamPermChips(
            value: member.permissions,
            onToggle: (key) => vm.toggleMemberPerm(member, key),
            disabled: saving || suspended,
            note: false,
          ),
          const SizedBox(height: 8),
          if (member.status == MemberStatus.active)
            _suspendSection(context, saving),
          if (suspended)
            _GhostAction(
              label: l10n.settings_reactivate_member,
              onPressed: saving ? null : () => vm.reactivate(member),
            ),
          if (state.confirmRemoveIds.contains(member.id))
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: l10n.settings_confirm_remove_member,
                    variant: AppButtonVariant.danger,
                    onPressed: saving ? null : () => vm.remove(member),
                    loading: saving,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton(
                    label: l10n.settings_cancel,
                    variant: AppButtonVariant.ghost,
                    onPressed: () => vm.cancelRemoveConfirm(member.id),
                  ),
                ),
              ],
            )
          else
            _GhostAction(
              label: l10n.settings_remove_from_team,
              bad: true,
              onPressed: saving ? null : () => vm.remove(member),
            ),
        ],
      ),
    );
  }

  /// قسم الإيقاف — زر شبح أولًا، وصف تأكيد (تأكيد + تراجع)
  /// بعد الضغطة الأولى (مرآة `TeamSection.tsx`).
  Widget _suspendSection(BuildContext context, bool saving) {
    final l10n = AppLocalizations.of(context);
    if (!state.confirmSuspendIds.contains(member.id)) {
      return _GhostAction(
        label: l10n.settings_suspend_member,
        onPressed: saving ? null : () => vm.suspend(member),
      );
    }
    return Row(
      children: [
        Expanded(
          child: AppButton(
            label: l10n.settings_confirm_suspend_member,
            onPressed: saving ? null : () => vm.suspend(member),
            loading: saving,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: AppButton(
            label: l10n.settings_cancel,
            variant: AppButtonVariant.ghost,
            onPressed: () => vm.cancelSuspendConfirm(member.id),
          ),
        ),
      ],
    );
  }
}
