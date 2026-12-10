import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_avatar.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/list_row.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/atrisk/domain/whatsapp.dart';
import 'package:mister/features/students/ui/enroll_student_sheet.dart';
import 'package:mister/features/students/ui/student_card_sheet.dart';
import 'package:mister/features/students/ui/student_detail_view_model.dart';
import 'package:mister/features/students/ui/student_form_sheet.dart';
import 'package:mister/features/students/ui/student_portal_link_sheet.dart';
import 'package:mister/features/students/ui/students_list_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

/// ملف طالب — مرآة StudentDetailPage عند 375px: ترويسة بلا شارة
/// دفع (قرار مالك 2026-11-30) وإجراءاتها، تبويبات، منطقة خطر
/// (أرشفة/استئناف/حذف ببوابة بصمة)، ومجموعات بتسجيل وإلغاء.
class StudentDetailView extends ConsumerStatefulWidget {
  const StudentDetailView({required this.studentId, super.key});

  final String studentId;

  @override
  ConsumerState<StudentDetailView> createState() => _StudentDetailViewState();
}

class _StudentDetailViewState extends ConsumerState<StudentDetailView> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final provider = studentDetailViewModelProvider(widget.studentId);
    final state = ref.watch(provider);
    final vm = ref.read(provider.notifier);

    return switch (state) {
      UiLoading<StudentDetailData>() ||
      UiInitial<StudentDetailData>() =>
        const LoadingState(),
      UiError<StudentDetailData>(:final error) => Center(
          child: ErrorState(
            message: localizeAppError(l10n, error),
            onRetry: vm.load,
          ),
        ),
      UiData<StudentDetailData>(:final value) => value.student == null
          ? EmptyState(
              icon: Icons.person_off_outlined,
              title: l10n.students_detail_not_found_title,
              hint: l10n.students_detail_not_found_hint,
            )
          : _body(context, value),
    };
  }

  Widget _body(BuildContext context, StudentDetailData data) {
    final l10n = AppLocalizations.of(context);
    final student = data.student!;
    final isAssistant = data.access.isAssistant;
    final tabs = [
      l10n.students_detail_tab_data,
      l10n.students_detail_tab_groups,
      l10n.students_detail_tab_att,
      if (!isAssistant) l10n.students_detail_tab_pay,
      l10n.students_detail_tab_grades,
      l10n.students_detail_tab_notes,
    ];
    if (_tab >= tabs.length) _tab = 0;
    final meta = [
      if (student.grade != null && student.grade!.isNotEmpty) student.grade!,
      if (student.school != null && student.school!.isNotEmpty)
        student.school!,
    ].join(' · ');
    final wa = buildWaLink(student.phone);

    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 24),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AppAvatar(name: student.name, size: 56),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                student.name,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            if (student.paused) ...[
                              const SizedBox(width: 8),
                              AppBadge(
                                label: l10n.students_badge_paused,
                                tone: AppBadgeTone.warn,
                              ),
                            ],
                          ],
                        ),
                        Text(
                          '${l10n.students_detail_code_prefix}'
                          '${student.publicCode}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (meta.isNotEmpty)
                          Text(
                            meta,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (student.phone != null && student.phone!.isNotEmpty)
                    AppButton(
                      label: l10n.students_detail_call_btn,
                      icon: Icons.call_outlined,
                      variant: AppButtonVariant.soft,
                      onPressed: () => launchUrl(
                        Uri.parse('tel:${student.phone}'),
                      ),
                    ),
                  if (wa != null)
                    AppButton(
                      label: l10n.students_detail_whatsapp_btn,
                      icon: Icons.chat_outlined,
                      variant: AppButtonVariant.soft,
                      onPressed: () => launchUrl(
                        Uri.parse(wa),
                        mode: LaunchMode.externalApplication,
                      ),
                    ),
                  AppButton(
                    label: l10n.students_detail_card_btn,
                    icon: Icons.badge_outlined,
                    variant: AppButtonVariant.soft,
                    onPressed: () => showStudentCardSheet(
                      context,
                      student: student,
                      groupNames: [
                        for (final e in data.enrollments)
                          data.groupName(e.groupId),
                      ],
                    ),
                  ),
                  AppButton(
                    label: l10n.students_detail_portal_btn,
                    icon: Icons.link,
                    variant: AppButtonVariant.soft,
                    onPressed: () => showStudentPortalLinkSheet(
                      context,
                      student: student,
                      kind: StudentPortalLinkKind.guardian,
                      isOwner: !isAssistant,
                    ),
                  ),
                  AppButton(
                    label: l10n.students_detail_student_portal_btn,
                    icon: Icons.school_outlined,
                    variant: AppButtonVariant.soft,
                    onPressed: () => showStudentPortalLinkSheet(
                      context,
                      student: student,
                      kind: StudentPortalLinkKind.student,
                      isOwner: !isAssistant,
                    ),
                  ),
                  AppButton(
                    label: l10n.students_form_edit_title,
                    icon: Icons.edit_outlined,
                    variant: AppButtonVariant.soft,
                    onPressed: () async {
                      final saved = await showStudentFormSheet(
                        context,
                        initial: student,
                      );
                      if (saved == true && context.mounted) {
                        ref
                            .read(
                              studentDetailViewModelProvider(widget.studentId)
                                  .notifier,
                            )
                            .load();
                        ref.invalidate(studentsListViewModelProvider);
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AppChipRow(
          children: [
            for (var i = 0; i < tabs.length; i++)
              AppChip(
                label: tabs[i],
                selected: _tab == i,
                onSelected: (_) => setState(() => _tab = i),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (_tab == 0) ...[
          _dataTab(context, data),
          const SizedBox(height: 12),
          _dangerZone(context, data),
        ] else if (_tab == 1)
          _groupsTab(context, data)
        else
          EmptyState(
            icon: Icons.hourglass_empty,
            title: l10n.students_detail_coming_soon_title,
            hint: l10n.students_detail_upcoming_notes,
          ),
      ],
    );
  }

  Widget _dataTab(BuildContext context, StudentDetailData data) {
    final l10n = AppLocalizations.of(context);
    final student = data.student!;
    final rows = <(String, String?)>[
      (l10n.students_grade_label, student.grade),
      (l10n.students_school_label, student.school),
      (l10n.students_student_phone_label, student.phone),
      (l10n.students_guardian_label, student.guardianName),
      (l10n.students_guardian_phone_label, student.guardianPhone),
      (l10n.students_detail_level_note_label, student.levelNote),
    ];
    return AppCard(
      child: Column(
        children: [
          for (final (label, value) in rows)
            AppListRow(title: label, trailing: Text(value ?? '—')),
        ],
      ),
    );
  }

  Widget _groupsTab(BuildContext context, StudentDetailData data) {
    final l10n = AppLocalizations.of(context);
    final student = data.student!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (data.enrollments.isEmpty)
          EmptyState(
            icon: Icons.groups_outlined,
            title: l10n.students_detail_no_groups_title,
            hint: l10n.students_detail_no_groups_hint,
          )
        else
          for (final e in data.enrollments) ...[
            AppCard(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          data.groupName(e.groupId),
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          _enrollPriceLine(
                            context,
                            data,
                            e.groupId,
                            e.priceOverride,
                            e.prepaidSessions,
                          ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  AppButton(
                    label: l10n.students_detail_cancel_enroll_btn,
                    variant: AppButtonVariant.danger,
                    onPressed: () async {
                      final confirmed = await showDangerConfirmSheet(
                        context,
                        title: l10n.students_detail_cancel_enroll_btn,
                        lines: [
                          l10n.students_detail_cancel_enroll_confirm(
                            data.groupName(e.groupId),
                            student.name,
                          ),
                        ],
                        confirmLabel: l10n.students_detail_cancel_enroll_btn,
                      );
                      if (!confirmed || !context.mounted) return;
                      final error = await ref
                          .read(
                            studentDetailViewModelProvider(widget.studentId)
                                .notifier,
                          )
                          .unenroll(e.id);
                      if (!context.mounted) return;
                      if (error != null) {
                        showAppToast(
                          context,
                          localizeAppError(l10n, error),
                        );
                      } else {
                        ref.invalidate(studentsListViewModelProvider);
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        AppButton(
          label: l10n.students_detail_enroll_btn,
          icon: Icons.group_add_outlined,
          full: true,
          onPressed: () async {
            final saved = await showEnrollStudentSheet(
              context,
              fixedStudent: student,
            );
            if (saved == true && context.mounted) {
              ref
                  .read(
                    studentDetailViewModelProvider(widget.studentId).notifier,
                  )
                  .load();
              ref.invalidate(studentsListViewModelProvider);
            }
          },
        ),
      ],
    );
  }

  String _enrollPriceLine(
    BuildContext context,
    StudentDetailData data,
    String groupId,
    double? priceOverride,
    int? prepaidSessions,
  ) {
    final l10n = AppLocalizations.of(context);
    final group = data.groupOf(groupId);
    final effective = priceOverride ?? group?.price ?? 0;
    final parts = <String>[
      l10n.students_detail_enroll_price(formatAmount(effective)).trim(),
      if (priceOverride != null) l10n.students_form_special_price_placeholder,
      if (prepaidSessions != null)
        '${l10n.students_form_prepaid_placeholder}: $prepaidSessions',
    ];
    return parts.join(' · ');
  }

  Widget _dangerZone(BuildContext context, StudentDetailData data) {
    final l10n = AppLocalizations.of(context);
    final student = data.student!;
    final vm = ref.read(
      studentDetailViewModelProvider(widget.studentId).notifier,
    );
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (student.paused) ...[
            Text(l10n.students_detail_archived_note),
            const SizedBox(height: 12),
            AppButton(
              label: l10n.students_detail_unarchive_btn,
              full: true,
              onPressed: () async {
                final error = await vm.setPaused(false);
                if (!context.mounted) return;
                if (error != null) {
                  showAppToast(context, localizeAppError(l10n, error));
                } else {
                  ref.invalidate(studentsListViewModelProvider);
                }
              },
            ),
          ] else ...[
            Text(l10n.students_detail_archive_note),
            const SizedBox(height: 12),
            AppButton(
              label: l10n.students_detail_archive_btn,
              variant: AppButtonVariant.danger,
              full: true,
              onPressed: () async {
                final confirmed = await showDangerConfirmSheet(
                  context,
                  title: l10n.students_detail_archive_btn,
                  lines: [
                    l10n.students_detail_archive_line1(student.name),
                    l10n.students_detail_archive_line2,
                    l10n.students_detail_archive_line3,
                    if (data.balance > 0)
                      l10n.students_detail_archive_balance_line(
                        formatAmount(data.balance),
                      ),
                  ],
                  confirmLabel: l10n.students_detail_confirm_archive,
                );
                if (!confirmed || !context.mounted) return;
                final error = await vm.setPaused(true);
                if (!context.mounted) return;
                if (error != null) {
                  showAppToast(context, localizeAppError(l10n, error));
                } else {
                  showAppSuccessToast(
                    context,
                    l10n.students_detail_archived_toast(student.name),
                  );
                  ref.invalidate(studentsListViewModelProvider);
                }
              },
            ),
          ],
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 12),
          if (data.access.isAssistant)
            Text(l10n.groups_delete_owner_only)
          else if (data.footprintError)
            Text(l10n.students_detail_footprint_error)
          else if (data.footprint == null)
            Text(l10n.students_detail_footprint_checking)
          else if (!data.footprint!.canDelete)
            Text(
              '${l10n.groups_delete_blocked_prefix}'
              '${l10n.students_detail_delete_blocked_body(
                '${data.footprint!.invoiceCount}',
                '${data.footprint!.paymentCount}',
              )}',
            )
          else ...[
            Text(l10n.students_detail_delete_allowed_note),
            const SizedBox(height: 12),
            AppButton(
              label: l10n.students_detail_delete_btn,
              variant: AppButtonVariant.danger,
              full: true,
              onPressed: () async {
                final fp = data.footprint!;
                final confirmed = await showDangerConfirmSheet(
                  context,
                  title: l10n.students_detail_delete_btn,
                  lines: [
                    l10n.students_detail_delete_line1(student.name),
                    l10n.students_detail_delete_line2,
                    l10n.students_detail_delete_line3(
                      '${fp.attendanceCount}',
                      '${fp.enrollmentCount}',
                      '${fp.scoreCount}',
                    ),
                  ],
                  confirmLabel: l10n.groups_confirm_delete,
                );
                if (!confirmed || !context.mounted) return;
                final error = await vm.deleteStudent();
                if (!context.mounted) return;
                if (error != null) {
                  showAppToast(context, localizeAppError(l10n, error));
                } else {
                  showAppSuccessToast(
                    context,
                    l10n.students_detail_deleted_toast(student.name),
                  );
                  ref.invalidate(studentsListViewModelProvider);
                  context.go('/students');
                }
              },
            ),
          ],
        ],
      ),
    );
  }
}
