import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_avatar.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_fab.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/list_row.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/students/domain/models/student.dart';
import 'package:mister/features/students/ui/student_form_sheet.dart';
import 'package:mister/features/students/ui/students_list_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

enum _StatusFilter { all, late, ok, paused }

/// الطلاب — مرآة StudentsPage عند 375px: بحث فوري، رقائق حالة
/// (الموقوفون في فلترهم فقط)، تصفية مجموعة، شارة رصيد بدلالة
/// الويب (موجب = باقي، صف بلا باقي = مسدد، لا صف = لا فواتير)،
/// وبوابات صلاحية/حد خطة.
class StudentsListView extends ConsumerStatefulWidget {
  const StudentsListView({super.key});

  @override
  ConsumerState<StudentsListView> createState() => _StudentsListViewState();
}

class _StudentsListViewState extends ConsumerState<StudentsListView> {
  String _query = '';
  String? _groupId;
  _StatusFilter _status = _StatusFilter.all;

  Future<void> _addStudent(StudentsData data) async {
    final l10n = AppLocalizations.of(context);
    if (data.access.studentsAtLimit) {
      await showAppSheet<void>(
        context,
        child: AppSheetScaffold(
          title: l10n.settings_usage_barrier_title,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.warning_amber_rounded, size: 40),
              const SizedBox(height: 12),
              Text(
                l10n.settings_usage_barrier_students_body,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                data.access.studentsLimit == null
                    ? '${data.access.studentsUsed}'
                    : '${data.access.studentsUsed} / ${data.access.studentsLimit}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              Text(
                l10n.settings_usage_barrier_contact,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      );
      return;
    }
    final saved = await showStudentFormSheet(context);
    if (saved == true && mounted) {
      showAppSuccessToast(context, l10n.students_add_student);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(studentsListViewModelProvider);
    final vm = ref.read(studentsListViewModelProvider.notifier);
    final data = switch (state) {
      UiData<StudentsData>(:final value) => value,
      _ => null,
    };
    final showFab = data != null &&
        data.access.canManageStudents &&
        data.access.canReadOperational;

    return Scaffold(
      body: switch (state) {
        UiLoading<StudentsData>() ||
        UiInitial<StudentsData>() =>
          const Padding(padding: EdgeInsets.all(16), child: SkeletonRows()),
        UiError<StudentsData>(:final error) => Center(
            child: ErrorState(
              message: localizeAppError(l10n, error),
              onRetry: vm.load,
            ),
          ),
        UiData<StudentsData>(:final value) => _body(context, value),
      },
      floatingActionButton: showFab
          ? AppFab(
              label: l10n.students_fab_new,
              tooltip: l10n.students_fab_add_aria,
              onPressed: () => _addStudent(data),
            )
          : null,
    );
  }

  List<Student> _filtered(StudentsData data) {
    final q = _query.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    return data.students.where((s) {
      if (_status == _StatusFilter.paused) {
        if (!s.paused) return false;
      } else if (s.paused) {
        return false;
      }
      if (_status == _StatusFilter.late && !(data.balanceOf(s.id) > 0)) {
        return false;
      }
      if (_status == _StatusFilter.ok &&
          !(data.hasInvoices(s.id) && data.balanceOf(s.id) <= 0)) {
        return false;
      }
      if (_groupId != null &&
          !data.enrollments
              .any((e) => e.studentId == s.id && e.groupId == _groupId)) {
        return false;
      }
      if (q.isNotEmpty) {
        final hay = [
          s.name,
          s.publicCode,
          s.phone ?? '',
          s.guardianPhone ?? '',
          s.school ?? '',
          s.grade ?? '',
        ].join(' ').toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  Widget _body(BuildContext context, StudentsData data) {
    final l10n = AppLocalizations.of(context);
    if (data.access.isAssistant && !data.access.canReadOperational) {
      return Center(
        child: EmptyState(
          icon: Icons.lock_outline,
          title: l10n.students_no_permission_title,
          hint: l10n.students_no_permission_body,
        ),
      );
    }
    final filtered = _filtered(data);
    final statusChips = <(_StatusFilter, String)>[
      (_StatusFilter.all, l10n.students_status_all),
      (_StatusFilter.late, l10n.students_status_late),
      (_StatusFilter.ok, l10n.students_status_ok),
      (_StatusFilter.paused, l10n.students_status_paused),
    ];

    // تجميع بمجموعة الطالب الأولى عند تعدد المجموعات وبلا فلتر
    // مجموعة (مرآة الويب) — «بلا مجموعة» أخيرًا دائمًا.
    final sections = <(String?, List<Student>)>[];
    if (data.groups.length > 1 && _groupId == null) {
      final order = <String>[];
      final byTitle = <String, List<Student>>{};
      for (final s in filtered) {
        final names = data.groupNamesOf(s.id);
        final title = names.isEmpty ? l10n.students_no_group : names.first;
        if (!byTitle.containsKey(title)) {
          byTitle[title] = [];
          order.add(title);
        }
        byTitle[title]!.add(s);
      }
      order.sort((a, b) {
        if (a == l10n.students_no_group) return 1;
        if (b == l10n.students_no_group) return -1;
        return 0;
      });
      for (final title in order) {
        sections.add((title, byTitle[title]!));
      }
    } else {
      sections.add((null, filtered));
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: l10n.students_search_placeholder,
                    prefixIcon: const Icon(Icons.search),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: l10n.students_import_action,
                icon: const Icon(Icons.upload_file_outlined),
                onPressed: () async {
                  await context.push('/students/import');
                  if (context.mounted) {
                    ref.read(studentsListViewModelProvider.notifier).load();
                  }
                },
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 16, end: 16),
          child: AppChipRow(
            children: [
              for (final (key, label) in statusChips)
                AppChip(
                  label: label,
                  selected: _status == key,
                  onSelected: (_) => setState(() => _status = key),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 16, end: 16),
          child: AppChipRow(
            children: [
              AppChip(
                label: l10n.students_all_groups,
                selected: _groupId == null,
                onSelected: (_) => setState(() => _groupId = null),
              ),
              for (final g in data.groups)
                AppChip(
                  label: g.name,
                  selected: _groupId == g.id,
                  onSelected: (sel) =>
                      setState(() => _groupId = sel ? g.id : null),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: data.students.isEmpty
              ? EmptyState(
                  icon: Icons.people_outline,
                  title: l10n.students_empty_none_title,
                  hint: l10n.students_empty_none_hint,
                  actionLabel: data.access.canManageStudents
                      ? l10n.students_add_student
                      : null,
                  onAction: data.access.canManageStudents
                      ? () => _addStudent(data)
                      : null,
                )
              : filtered.isEmpty
                  ? EmptyState(
                      icon: Icons.search_off,
                      title: l10n.students_empty_no_match_title,
                      hint: l10n.students_empty_no_match_hint,
                    )
                  : RefreshIndicator(
                      onRefresh:
                          ref.read(studentsListViewModelProvider.notifier).load,
                      child: ListView(
                        children: [
                          for (final (title, items) in sections) ...[
                            if (title != null)
                              Padding(
                                padding: const EdgeInsetsDirectional.fromSTEB(
                                  16,
                                  12,
                                  16,
                                  4,
                                ),
                                child: Text(
                                  l10n.students_section_header(
                                    items.length,
                                    title,
                                  ),
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall,
                                ),
                              ),
                            for (final s in items)
                              _studentRow(context, data, s),
                          ],
                          const SizedBox(height: 76),
                        ],
                      ),
                    ),
        ),
      ],
    );
  }

  Widget _studentRow(BuildContext context, StudentsData data, Student s) {
    final l10n = AppLocalizations.of(context);
    final names = data.groupNamesOf(s.id);
    final details = [
      if (s.grade != null && s.grade!.isNotEmpty) s.grade!,
      if (names.isNotEmpty) names.join(l10n.students_name_separator),
    ].join(' · ');
    final balance = data.balanceOf(s.id);
    final Widget? badge = data.access.isAssistant
        ? null
        : balance > 0
            ? AppBadge(
                label: l10n.students_badge_due(formatAmount(balance)),
                tone: AppBadgeTone.warn,
              )
            : data.hasInvoices(s.id)
                ? AppBadge(
                    label: l10n.students_badge_paid,
                    tone: AppBadgeTone.ok,
                  )
                : AppBadge(label: l10n.students_badge_no_invoices);
    return Opacity(
      opacity: s.paused ? 0.6 : 1,
      child: AppListRow(
        leading: AppAvatar(name: s.name),
        title: s.name,
        subtitle: details.isEmpty ? null : details,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (s.paused) ...[
              AppBadge(
                label: l10n.students_badge_paused,
                tone: AppBadgeTone.warn,
              ),
              const SizedBox(width: 6),
            ],
            if (badge != null) badge,
          ],
        ),
        onTap: () => context.push('/students/${s.id}'),
      ),
    );
  }
}
