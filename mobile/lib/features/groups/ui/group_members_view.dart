import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_avatar.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/groups/domain/group_slots.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/groups/ui/enroll_student_sheet.dart';
import 'package:mister/features/groups/ui/group_booking_link_card.dart';
import 'package:mister/features/groups/ui/group_form_sheet.dart';
import 'package:mister/features/groups/ui/group_members_view_model.dart';
import 'package:mister/features/groups/ui/group_shared_widgets.dart';
import 'package:mister/features/groups/ui/group_star_cheer.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

/// تفاصيل مجموعة — مرآة `GroupDetailPage.tsx`: احتفال نجمة،
/// ترويسة (مساعد أول سطر، فوترة/سعر، كل موعد بسطر، قاعة، سعة،
/// روابط ملازم، تعديل/قائمة طلاب/إضافة طالب/واجبات)، روستر بسعر
/// فعلي/خاص ومدفوع مسبقًا، قائمة انتظار مدمجة (قبول/حذف/إضافة)،
/// بطاقة رابط حجز، ومنطقة خطر (أرشفة/إلغاء/حذف نهائي ببصمة).
/// قائمة الطلاب/الواجبات تفتحان شاشتيهما الحاليتين — ترشيح
/// `?group=` لا مقابل له في مسارات فلاتر بعد (فجوة مسماة).
class GroupMembersView extends ConsumerStatefulWidget {
  const GroupMembersView({required this.groupId, super.key});

  final String groupId;

  @override
  ConsumerState<GroupMembersView> createState() => _GroupMembersViewState();
}

class _GroupMembersViewState extends ConsumerState<GroupMembersView> {
  final TextEditingController _wlName = TextEditingController();
  final TextEditingController _wlPhone = TextEditingController();
  final TextEditingController _wlNote = TextEditingController();
  String? _wlError;
  String? _wlActionError;
  String? _wlActionId;
  bool _wlAdding = false;
  bool _dangerBusy = false;

  @override
  void dispose() {
    _wlName.dispose();
    _wlPhone.dispose();
    _wlNote.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final provider = groupMembersViewModelProvider(widget.groupId);
    final state = ref.watch(provider);
    final vm = ref.read(provider.notifier);
    return switch (state) {
      UiLoading<GroupMembersData>() ||
      UiInitial<GroupMembersData>() =>
        const LoadingState(),
      UiError<GroupMembersData>(:final error) => Center(
          child: ErrorState(
            message: localizeAppError(l10n, error),
            onRetry: vm.load,
          ),
        ),
      UiData<GroupMembersData>(:final value) => value.group == null
          ? EmptyState(
              icon: Icons.groups_outlined,
              title: l10n.groups_detail_not_found_title,
              hint: l10n.groups_detail_not_found_hint,
            )
          : RefreshIndicator(
              onRefresh: vm.load,
              child: _body(context, value),
            ),
    };
  }

  Widget _body(BuildContext context, GroupMembersData data) {
    final group = data.group!;
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 24),
      children: [
        GroupStarCheer(
          teacherId: data.teacherId,
          groupId: group.id,
          studentsCount: data.members.length,
          sessionsCount: data.footprint?.sessionCount,
        ),
        _headerCard(context, data),
        const SizedBox(height: 20),
        _rosterSection(context, data),
        const SizedBox(height: 20),
        _waitlistSection(context, data),
        GroupBookingLinkCard(
          groupId: group.id,
          groupName: group.name,
          archived: group.archivedAt != null,
        ),
        const SizedBox(height: 20),
        _dangerCard(context, data),
      ],
    );
  }

  Widget _headerCard(BuildContext context, GroupMembersData data) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    final group = data.group!;
    final archived = group.archivedAt != null;
    final assistant = displayAssistantName(group.assistantName ?? '');
    final safeLinks = [
      for (final l in group.links)
        if (safeExternalUrl(l) != null) (label: l, href: safeExternalUrl(l)!),
    ];
    final metaStyle =
        theme.textTheme.bodyMedium?.copyWith(color: colors.muted, height: 1.5);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Text(
                      group.name,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (archived)
                      AppBadge(
                        label: l10n.groups_badge_archived,
                        tone: AppBadgeTone.warn,
                      ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(Icons.edit_outlined, color: colors.primary),
                tooltip: l10n.groups_edit,
                onPressed: () => _openEdit(context, data),
              ),
            ],
          ),
          if (archived) ...[
            const SizedBox(height: 4),
            Text(l10n.groups_archived_info, style: metaStyle),
          ],
          const SizedBox(height: 4),
          if (assistant.isNotEmpty)
            Text(l10n.groups_detail_assistant(assistant), style: metaStyle),
          Text(
            '${billingTypeLabel(l10n, group.billingType)} · '
            '${formatMoney(l10n, group.price)}',
            style: metaStyle,
          ),
          for (final s in group.slots)
            Text(
              '${weekdayFullName(l10n, s.day)} · '
              '${formatTimeOfDay(s.startTime)} '
              '${l10n.groups_detail_duration('${s.durationMinutes}')}',
              style: metaStyle,
            ),
          if (group.room != null && group.room!.isNotEmpty)
            Row(
              children: [
                Icon(Icons.place_outlined, size: 16, color: colors.muted),
                const SizedBox(width: 4),
                Expanded(child: Text(group.room!, style: metaStyle)),
              ],
            ),
          if (group.capacity != null) ...[
            const SizedBox(height: 8),
            GroupCapacityBar(
              // ترتيب وسائط gen-l10n أبجدي: (capacity, done).
              label: l10n.groups_detail_capacity(
                '${group.capacity}',
                '${data.activeCount}',
              ),
              count: data.activeCount,
              capacity: group.capacity!,
            ),
          ],
          for (final link in safeLinks)
            InkWell(
              onTap: () => launchUrl(
                Uri.parse(link.href),
                mode: LaunchMode.externalApplication,
              ),
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                alignment: AlignmentDirectional.centerStart,
                child: Row(
                  children: [
                    Icon(Icons.link, size: 16, color: colors.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          link.label,
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: colors.primary),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: l10n.groups_view_in_students,
                  icon: Icons.groups_outlined,
                  variant: AppButtonVariant.soft,
                  full: true,
                  compact: true,
                  onPressed: () => context.push('/students'),
                ),
              ),
              if (!archived) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton(
                    label: l10n.groups_add_student_btn,
                    icon: Icons.person_add_outlined,
                    full: true,
                    compact: true,
                    onPressed: () => _openEnroll(context, data),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Expanded(
                child: AppButton(
                  label: l10n.groups_homework_btn,
                  icon: Icons.assignment_turned_in_outlined,
                  variant: AppButtonVariant.soft,
                  full: true,
                  compact: true,
                  onPressed: () => context.push('/homework'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _openEdit(BuildContext context, GroupMembersData data) async {
    final result = await showGroupFormSheet(
      context,
      initial: data.group,
      groups: data.groups,
    );
    if (result == null || !context.mounted) return;
    if (result.resync != null) showResyncToast(context, result.resync!);
    await ref
        .read(groupMembersViewModelProvider(widget.groupId).notifier)
        .load();
  }

  Future<void> _openEnroll(BuildContext context, GroupMembersData data) async {
    final saved = await showEnrollStudentSheet(
      context,
      group: data.group!,
      excludeStudentIds: {for (final m in data.members) m.studentId},
    );
    if (saved == true) {
      await ref
          .read(groupMembersViewModelProvider(widget.groupId).notifier)
          .load();
    }
  }

  Widget _rosterSection(BuildContext context, GroupMembersData data) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final group = data.group!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.groups_roster_title(data.members.length),
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        if (data.members.isEmpty)
          EmptyState(
            icon: Icons.groups_outlined,
            title: l10n.groups_roster_empty_title,
            hint: l10n.groups_roster_empty_hint,
          )
        else
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < data.members.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _memberRow(context, group, data.members[i]),
                ],
              ],
            ),
          ),
        // كود الطالب لا يظهر هنا بقرار الويب (3A-341) — مكانه البروفايل.
      ],
    );
  }

  Widget _memberRow(BuildContext context, Group group, GroupMember m) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    final segments = [
      l10n.groups_detail_actual_price(
        formatMoney(l10n, m.priceOverride ?? group.price),
      ),
      if (m.priceOverride != null) l10n.groups_detail_special_price.trim(),
      if (m.prepaidSessions != null)
        l10n.groups_detail_prepaid(m.prepaidSessions!).trim(),
    ];
    return Opacity(
      opacity: m.studentPaused ? 0.6 : 1,
      child: InkWell(
        onTap: () => context.push('/students/${m.studentId}'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              AppAvatar(name: m.studentName),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            m.studentName,
                            style: theme.textTheme.bodyLarge
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (m.studentPaused)
                          AppBadge(
                            label: l10n.groups_badge_paused,
                            tone: AppBadgeTone.warn,
                          ),
                      ],
                    ),
                    Wrap(
                      spacing: 4,
                      children: [
                        for (final seg in segments)
                          Text(
                            seg,
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: colors.muted),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _waitlistSection(BuildContext context, GroupMembersData data) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    final archived = data.group!.archivedAt != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.groups_waitlist_title(data.waitlist.length),
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (data.waitlist.isEmpty)
                Text(
                  l10n.groups_waitlist_empty,
                  style:
                      theme.textTheme.bodySmall?.copyWith(color: colors.muted),
                )
              else
                for (var i = 0; i < data.waitlist.length; i++) ...[
                  if (i > 0) const Divider(height: 17),
                  _waitlistRow(context, data.waitlist[i]),
                ],
              if (_wlActionError != null) ...[
                const SizedBox(height: 8),
                FormError(message: _wlActionError!),
              ],
              const Divider(height: 25),
              if (archived)
                Text(
                  l10n.groups_wl_archived_note,
                  style:
                      theme.textTheme.bodySmall?.copyWith(color: colors.muted),
                )
              else ...[
                AppTextField(
                  label: l10n.groups_wl_name_label,
                  controller: _wlName,
                  hint: l10n.groups_wl_name_placeholder,
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: AppTextField(
                          label: l10n.groups_wl_phone_label,
                          controller: _wlPhone,
                          hint: '01xxxxxxxxx',
                          keyboardType: TextInputType.phone,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: AppTextField(
                        label: l10n.groups_wl_note_label,
                        controller: _wlNote,
                      ),
                    ),
                  ],
                ),
                if (_wlError != null) ...[
                  const SizedBox(height: 12),
                  FormError(message: _wlError!),
                ],
                const SizedBox(height: 12),
                AppButton(
                  label:
                      _wlAdding ? l10n.groups_adding : l10n.groups_wl_add_btn,
                  variant: AppButtonVariant.soft,
                  full: true,
                  loading: _wlAdding,
                  onPressed: _wlAdding ? null : _submitWaitlist,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _waitlistRow(BuildContext context, GroupWaitlist w) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    final acting = _wlActionId == w.id;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    w.name,
                    style: theme.textTheme.bodyLarge
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  if (w.source == 'booking_page')
                    AppBadge(
                      label: l10n.groups_wl_source_booking,
                      tone: AppBadgeTone.primary,
                    ),
                  if (w.wantsTrial)
                    AppBadge(
                      label: l10n.groups_wl_wants_trial,
                      tone: AppBadgeTone.warn,
                    ),
                ],
              ),
              if (w.note != null && w.note!.isNotEmpty)
                Text(
                  w.note!,
                  style:
                      theme.textTheme.bodySmall?.copyWith(color: colors.muted),
                ),
              if (w.phone != null && w.phone!.isNotEmpty)
                InkWell(
                  onTap: () => launchUrl(Uri.parse('tel:${w.phone}')),
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      w.phone!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        IconButton(
          icon: acting
              ? const SizedBox(
                  width: 19,
                  height: 19,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(Icons.check, size: 19, color: colors.okText),
          tooltip: l10n.groups_wl_accept_btn,
          onPressed: acting ? null : () => _acceptWaitlist(context, w),
        ),
        IconButton(
          icon: Icon(Icons.delete_outline, size: 19, color: colors.badText),
          tooltip: l10n.groups_wl_delete_btn,
          onPressed: acting ? null : () => _deleteWaitlist(context, w),
        ),
      ],
    );
  }

  Future<void> _acceptWaitlist(BuildContext context, GroupWaitlist w) async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _wlActionError = null;
      _wlActionId = w.id;
    });
    final error = await ref
        .read(groupMembersViewModelProvider(widget.groupId).notifier)
        .acceptWaitlist(
          w,
          trialNote: l10n.groups_api_trial_note,
          bookingNote:
              w.note == null ? null : l10n.groups_api_booking_note(w.note!),
        );
    if (!mounted) return;
    setState(() => _wlActionId = null);
    if (error != null) {
      setState(() => _wlActionError = l10n.groups_wl_accept_error);
    } else if (context.mounted) {
      showAppSuccessToast(context, l10n.groups_wl_accepted_toast(w.name));
    }
  }

  Future<void> _deleteWaitlist(BuildContext context, GroupWaitlist w) async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _wlActionError = null;
      _wlActionId = w.id;
    });
    final error = await ref
        .read(groupMembersViewModelProvider(widget.groupId).notifier)
        .deleteWaitlist(w.id);
    if (!mounted) return;
    setState(() => _wlActionId = null);
    if (error != null) {
      setState(() => _wlActionError = l10n.groups_wl_remove_error);
    } else if (context.mounted) {
      showAppSuccessToast(context, l10n.groups_wl_removed_toast(w.name));
    }
  }

  Future<void> _submitWaitlist() async {
    final l10n = AppLocalizations.of(context);
    if (_wlName.text.trim().isEmpty) {
      setState(() => _wlError = l10n.groups_wl_name_required);
      return;
    }
    setState(() {
      _wlAdding = true;
      _wlError = null;
    });
    final error = await ref
        .read(groupMembersViewModelProvider(widget.groupId).notifier)
        .addWaitlist(
          WaitlistInput(
            name: _wlName.text.trim(),
            phone: _wlPhone.text.trim().isEmpty ? null : _wlPhone.text.trim(),
            note: _wlNote.text.trim().isEmpty ? null : _wlNote.text.trim(),
          ),
        );
    if (!mounted) return;
    setState(() => _wlAdding = false);
    if (error != null) {
      setState(() => _wlError = localizeAppError(l10n, error));
    } else {
      _wlName.clear();
      _wlPhone.clear();
      _wlNote.clear();
    }
  }

  Widget _dangerCard(BuildContext context, GroupMembersData data) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    final group = data.group!;
    final archived = group.archivedAt != null;
    final noteStyle = theme.textTheme.bodySmall?.copyWith(color: colors.muted);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                size: 20,
                color: colors.badText,
              ),
              const SizedBox(width: 8),
              Text(
                l10n.groups_danger_title,
                style:
                    theme.textTheme.titleSmall?.copyWith(color: colors.badText),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (archived) ...[
            AppButton(
              label: l10n.groups_unarchive_btn,
              icon: Icons.unarchive_outlined,
              full: true,
              loading: _dangerBusy,
              onPressed: _dangerBusy ? null : () => _unarchive(context, data),
            ),
            const SizedBox(height: 8),
            Text(l10n.groups_unarchive_note, style: noteStyle),
          ] else ...[
            AppButton(
              label: l10n.groups_archive_btn,
              icon: Icons.archive_outlined,
              variant: AppButtonVariant.ghost,
              full: true,
              onPressed: () => _confirmArchive(context, data),
            ),
            const SizedBox(height: 8),
            Text(l10n.groups_archive_note, style: noteStyle),
          ],
          const Divider(height: 25),
          if (data.access.isAssistant)
            Text(l10n.groups_delete_owner_only, style: noteStyle)
          else if (data.footprintError)
            Text(
              l10n.groups_footprint_error,
              style: theme.textTheme.bodySmall?.copyWith(color: colors.badText),
            )
          else if (data.footprint == null)
            Text(l10n.groups_footprint_checking, style: noteStyle)
          else if (data.footprint!.canDelete) ...[
            AppButton(
              label: l10n.groups_delete_btn,
              icon: Icons.delete_outline,
              variant: AppButtonVariant.danger,
              full: true,
              onPressed: () => _confirmDelete(context, data),
            ),
            const SizedBox(height: 8),
            Text(l10n.groups_delete_allowed_note, style: noteStyle),
          ] else
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: l10n.groups_delete_blocked_prefix,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.badText,
                    ),
                  ),
                  TextSpan(
                    // ترتيب الوسائط أبجدي: assessments, enrollments,
                    // invoices, sessions — يتحقق منه analyze.
                    text: l10n.groups_delete_blocked_body(
                      '${data.footprint!.assessmentCount}',
                      '${data.footprint!.enrollmentCount}',
                      '${data.footprint!.invoiceCount}',
                      '${data.footprint!.sessionCount}',
                    ),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _unarchive(BuildContext context, GroupMembersData data) async {
    final l10n = AppLocalizations.of(context);
    setState(() => _dangerBusy = true);
    final error = await ref
        .read(groupMembersViewModelProvider(widget.groupId).notifier)
        .unarchive();
    if (!mounted) return;
    setState(() => _dangerBusy = false);
    if (!context.mounted) return;
    if (error != null) {
      showAppToast(context, localizeAppError(l10n, error));
    } else {
      showAppSuccessToast(
        context,
        l10n.groups_unarchived_toast(data.group!.name),
      );
    }
  }

  Future<void> _confirmArchive(
    BuildContext context,
    GroupMembersData data,
  ) async {
    final l10n = AppLocalizations.of(context);
    final group = data.group!;
    final confirmed = await showDangerConfirmSheet(
      context,
      title: l10n.groups_archive_btn,
      entityName: group.name,
      lines: [
        l10n.groups_archive_line1(group.name),
        l10n.groups_archive_line2,
        l10n.groups_archive_line3,
      ],
      confirmLabel: l10n.groups_confirm_archive,
    );
    if (!confirmed || !context.mounted) return;
    final error = await ref
        .read(groupMembersViewModelProvider(widget.groupId).notifier)
        .archive();
    if (!context.mounted) return;
    if (error != null) {
      showAppToast(context, localizeAppError(l10n, error));
    } else {
      showAppSuccessToast(context, l10n.groups_archived_toast(group.name));
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    GroupMembersData data,
  ) async {
    final l10n = AppLocalizations.of(context);
    final group = data.group!;
    final waitlistCount = data.footprint?.waitlistCount ?? 0;
    final confirmed = await showDangerConfirmSheet(
      context,
      title: l10n.groups_delete_btn,
      entityName: group.name,
      lines: [
        l10n.groups_delete_line1(group.name),
        l10n.groups_delete_line2,
        if (waitlistCount > 0) l10n.groups_delete_line_waitlist(waitlistCount),
      ],
      confirmLabel: l10n.groups_confirm_delete,
    );
    if (!confirmed || !context.mounted) return;
    final error = await ref
        .read(groupMembersViewModelProvider(widget.groupId).notifier)
        .deleteGroup();
    if (!context.mounted) return;
    if (error != null) {
      showAppToast(context, localizeAppError(l10n, error));
    } else {
      showAppSuccessToast(context, l10n.groups_deleted_toast(group.name));
      context.go('/groups');
    }
  }
}
