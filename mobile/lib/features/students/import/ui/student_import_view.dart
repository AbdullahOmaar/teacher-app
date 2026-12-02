import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/students/import/domain/import_logic.dart';
import 'package:mister/features/students/import/ui/import_reason_l10n.dart';
import 'package:mister/features/students/import/ui/student_import_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة «استيراد طلاب من ملف Excel / CSV» (عقود v3.10 ‏§9-12 هـ —
/// مرآة `StudentImportSheet` في الويب): اختيار ملف ← معاينة كاملة
/// بحالة كل صف قبل أي حفظ (رسم أعمدة قابل للتعديل + اختيار
/// مجموعة + تحذير حد غير حاجب) ← تقرير النتيجة. الصفوف المكررة
/// مستبعدة افتراضيًا مع تضمين صريح لكل صف، وأخطاء الصفوف لا
/// توقف بقية الاستيراد أبدًا.
class StudentImportView extends ConsumerWidget {
  const StudentImportView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(studentImportViewModelProvider);
    final vm = ref.read(studentImportViewModelProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.students_import_title)),
      body: switch (state.refsStatus) {
        UiLoading<bool>() || UiInitial<bool>() => const LoadingState(),
        UiError<bool>(:final error) => Center(
            child: ErrorState(
              message: localizeAppError(l10n, error),
              onRetry: vm.load,
            ),
          ),
        UiData<bool>() => switch (state.step) {
            StudentImportStep.pick => _pickStep(context, ref, state),
            StudentImportStep.preview => _previewStep(context, ref, state),
            StudentImportStep.done => _doneStep(context, state),
          },
      },
      bottomNavigationBar: switch (state.step) {
        StudentImportStep.preview => _previewFooter(context, ref, state),
        StudentImportStep.done => Padding(
            padding: const EdgeInsets.all(16),
            child: AppButton(
              label: l10n.invoices_sheet_ok,
              full: true,
              onPressed: () => context.pop(),
            ),
          ),
        StudentImportStep.pick => null,
      },
    );
  }

  // --- خطوة الاختيار ---

  Widget _pickStep(
    BuildContext context,
    WidgetRef ref,
    StudentImportViewState state,
  ) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final vm = ref.read(studentImportViewModelProvider.notifier);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          l10n.students_import_intro,
          style: TextStyle(color: colors.muted, fontSize: 13.5, height: 1.8),
        ),
        const SizedBox(height: 16),
        Text(
          l10n.students_import_template_title,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Text(
          l10n.students_import_template_hint,
          style: TextStyle(color: colors.muted, fontSize: 13.5, height: 1.8),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: l10n.students_import_template_excel,
                variant: AppButtonVariant.soft,
                icon: Icons.table_chart_outlined,
                onPressed: state.templateBusy
                    ? null
                    : () => vm.downloadTemplate(excel: true),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AppButton(
                label: l10n.students_import_template_csv,
                variant: AppButtonVariant.soft,
                icon: Icons.description_outlined,
                onPressed: state.templateBusy
                    ? null
                    : () => vm.downloadTemplate(excel: false),
              ),
            ),
          ],
        ),
        if (state.templateError) ...[
          const SizedBox(height: 8),
          _errorNote(context, l10n.students_import_template_error),
        ],
        const SizedBox(height: 20),
        Text(
          l10n.students_import_pick_title,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        AppButton(
          label: state.parsing
              ? l10n.students_import_reading_file
              : l10n.students_import_pick_file_btn,
          full: true,
          loading: state.parsing,
          icon: Icons.upload_file_outlined,
          onPressed: state.parsing ? null : vm.pickFile,
        ),
        if (state.parseError != null) ...[
          const SizedBox(height: 12),
          _errorNote(
            context,
            localizeImportReason(l10n, state.parseError!),
          ),
        ],
      ],
    );
  }

  // --- خطوة المعاينة ---

  Widget _previewStep(
    BuildContext context,
    WidgetRef ref,
    StudentImportViewState state,
  ) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final vm = ref.read(studentImportViewModelProvider.notifier);
    final file = state.file!;
    final activeGroups =
        state.groups.where((g) => g.archivedAt == null).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: l10n.students_import_file_prefix),
              TextSpan(
                text: file.fileName,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              TextSpan(
                text: l10n.students_import_file_suffix(state.classified.length),
              ),
            ],
            style: const TextStyle(fontSize: 13.5),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            AppBadge(
              label: l10n.students_import_ready_badge(state.readyCount),
              tone: AppBadgeTone.ok,
            ),
            AppBadge(
              label: l10n.students_import_duplicate_badge(state.duplicateCount),
              tone: AppBadgeTone.warn,
            ),
            AppBadge(
              label: l10n.students_import_error_badge(state.errorCount),
              tone: AppBadgeTone.bad,
            ),
          ],
        ),
        const SizedBox(height: 16),
        AppSelectField<String?>(
          label: l10n.students_import_group_label,
          value: state.selectedGroupId,
          items: [
            DropdownMenuItem<String?>(
              value: null,
              child: Text(l10n.students_import_no_group_option),
            ),
            for (final g in activeGroups)
              DropdownMenuItem<String?>(
                value: g.id,
                child: Text(
                  l10n.students_import_group_option(
                    g.name,
                    _priceText(g.price),
                  ),
                ),
              ),
          ],
          onChanged: vm.setSelectedGroup,
        ),
        if (state.selectedGroupId != null) ...[
          const SizedBox(height: 6),
          Text(
            l10n.students_import_group_note,
            style: TextStyle(color: colors.muted, fontSize: 12, height: 1.7),
          ),
        ],
        const SizedBox(height: 20),
        Text(
          l10n.students_import_mapping_title,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (!state.hasNameColumn) ...[
          _errorNote(context, l10n.students_import_no_name_column_error),
          const SizedBox(height: 8),
        ],
        for (var colIdx = 0; colIdx < file.headers.length; colIdx++) ...[
          AppSelectField<ImportField?>(
            key: ValueKey('import-col-$colIdx'),
            label: l10n.students_import_column_label(
              file.headers[colIdx].isNotEmpty
                  ? file.headers[colIdx]
                  : l10n.students_import_column_fallback('${colIdx + 1}'),
            ),
            value: state.mapping[colIdx],
            items: [
              DropdownMenuItem<ImportField?>(
                value: null,
                child: Text(l10n.students_import_ignore_column),
              ),
              for (final field in ImportField.values)
                DropdownMenuItem<ImportField?>(
                  value: field,
                  child: Text(importFieldLabel(l10n, field)),
                ),
            ],
            onChanged: (field) => vm.setMapping(colIdx, field),
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 8),
        Text(
          l10n.students_import_preview_title,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (state.limitWarning != null) ...[
          _warningNote(context, _limitWarningText(l10n, state)),
          const SizedBox(height: 8),
        ],
        if (state.importError) ...[
          _errorNote(context, l10n.students_import_error_fallback),
          const SizedBox(height: 8),
        ],
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final c in state.classified)
                _previewRow(context, ref, state, c),
            ],
          ),
        ),
      ],
    );
  }

  Widget _previewRow(
    BuildContext context,
    WidgetRef ref,
    StudentImportViewState state,
    ClassifiedRow c,
  ) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final vm = ref.read(studentImportViewModelProvider.notifier);
    final included = state.isIncluded(c);
    final phoneCode = [
      if (c.row.phone != null) c.row.phone!,
      if (c.row.code != null) c.row.code!,
    ].join(' · ');

    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.border, width: 0.5)),
      ),
      padding: const EdgeInsetsDirectional.fromSTEB(4, 6, 12, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Checkbox(
            value: included,
            onChanged: c.status == ImportRowStatus.error
                ? null
                : (v) => vm.setInclude(c.row.rowNumber, v ?? false),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.row.name.isEmpty ? '—' : c.row.name,
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w600,),
                  ),
                  Text(
                    l10n.students_import_row_line('${c.row.rowNumber}') +
                        (c.row.grade != null
                            ? l10n.students_meta_item(c.row.grade!)
                            : ''),
                    style: TextStyle(color: colors.muted, fontSize: 12),
                  ),
                  if (phoneCode.isNotEmpty)
                    Text(
                      phoneCode,
                      style: TextStyle(color: colors.muted, fontSize: 12.5),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                AppBadge(
                  label: switch (c.status) {
                    ImportRowStatus.ready => l10n.students_import_status_ready,
                    ImportRowStatus.duplicate =>
                      l10n.students_import_status_duplicate,
                    ImportRowStatus.error => l10n.students_import_status_error,
                  },
                  tone: switch (c.status) {
                    ImportRowStatus.ready => AppBadgeTone.ok,
                    ImportRowStatus.duplicate => AppBadgeTone.warn,
                    ImportRowStatus.error => AppBadgeTone.bad,
                  },
                ),
                if (c.reason != null)
                  Container(
                    constraints: const BoxConstraints(maxWidth: 170),
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      localizeImportReason(l10n, c.reason!),
                      style: TextStyle(color: colors.muted, fontSize: 12),
                    ),
                  ),
                if (c.status == ImportRowStatus.duplicate)
                  Container(
                    constraints: const BoxConstraints(maxWidth: 170),
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      included
                          ? l10n.students_import_duplicate_included
                          : l10n.students_import_duplicate_excluded,
                      style: TextStyle(color: colors.muted, fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _previewFooter(
    BuildContext context,
    WidgetRef ref,
    StudentImportViewState state,
  ) {
    final l10n = AppLocalizations.of(context);
    final vm = ref.read(studentImportViewModelProvider.notifier);
    final disabled =
        state.importing || state.importCount == 0 || !state.hasNameColumn;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: AppButton(
              label: state.importing
                  ? l10n.students_import_importing
                  : l10n.students_import_import_btn(state.importCount),
              loading: state.importing,
              icon: Icons.upload_outlined,
              onPressed: disabled
                  ? null
                  : () => vm.runImport(
                        guardianNameFor: l10n.students_imp_api_guardian_default,
                      ),
            ),
          ),
          const SizedBox(width: 8),
          AppButton(
            label: l10n.shell_back,
            variant: AppButtonVariant.ghost,
            onPressed: state.importing ? null : vm.backToPick,
          ),
        ],
      ),
    );
  }

  // --- خطوة النتيجة ---

  Widget _doneStep(BuildContext context, StudentImportViewState state) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final result = state.result!;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          l10n.students_import_done_title,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            AppBadge(
              label: l10n.students_import_created_badge(result.created),
              tone: AppBadgeTone.ok,
            ),
            if (result.enrolled > 0)
              AppBadge(
                label: l10n.students_import_enrolled_badge(result.enrolled),
                tone: AppBadgeTone.primary,
              ),
            AppBadge(
              label: l10n.students_import_skipped_badge(result.skipped),
              tone: AppBadgeTone.warn,
            ),
            if (result.failed > 0)
              AppBadge(
                label: l10n.students_import_failed_badge(result.failed),
                tone: AppBadgeTone.bad,
              ),
          ],
        ),
        if (result.errors.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: colors.badSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final e in result.errors)
                  Text(
                    l10n.students_imp_api_row_failed(
                      localizeImportReason(l10n, e.reason),
                      e.name,
                      '${e.rowNumber}',
                    ),
                    style: TextStyle(
                      color: colors.badText,
                      fontSize: 12,
                      height: 1.8,
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text(
          l10n.students_import_done_note,
          style: TextStyle(color: colors.muted, fontSize: 13.5, height: 1.8),
        ),
      ],
    );
  }

  // --- قطع مشتركة ---

  String _limitWarningText(
    AppLocalizations l10n,
    StudentImportViewState state,
  ) {
    return switch (state.limitWarning) {
      PlanLimitReached(:final used, :final limit) =>
        l10n.students_import_plan_limit_reached(used, limit),
      PlanLimitExceeds(
        :final used,
        :final limit,
        :final importCount,
        :final saveable
      ) =>
        l10n.students_import_plan_limit_warning(
          used,
          limit,
          importCount,
          saveable,
        ),
      null => '',
    };
  }

  String _priceText(double price) => price == price.truncateToDouble()
      ? price.toInt().toString()
      : price.toString();

  Widget _errorNote(BuildContext context, String message) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.badSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        message,
        style: TextStyle(color: colors.badText, fontSize: 13.5, height: 1.8),
      ),
    );
  }

  Widget _warningNote(BuildContext context, String message) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.warnSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        message,
        style: TextStyle(color: colors.warnText, fontSize: 13.5, height: 1.8),
      ),
    );
  }
}
