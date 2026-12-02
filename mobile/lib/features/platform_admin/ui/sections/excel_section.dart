import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/platform_admin/data/admin_excel_file_service.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_excel_models.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_excel.dart'
    as excel;
import 'package:mister/features/platform_admin/ui/platform_admin_sections_view_model.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_view_model.dart';
import 'package:mister/features/platform_admin/ui/widgets/admin_panel_section.dart';
import 'package:mister/l10n/app_localizations.dart';

/// قسم Excel — مرآة `ExcelSection` في الويب: تصدير مساحات
/// العمل xlsx حقيقيًا (مشاركة نظام) + قالب استيراد + استيراد
/// قائمة السماح بملخصه وصفوفه المفصّلة. المنطق النقي كله في
/// طبقة البيانات؛ هنا الانتقاؤ والعرض بس.
class AdminExcelSection extends ConsumerWidget {
  const AdminExcelSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final panel = ref.watch(platformAdminViewModelProvider);
    final sections = ref.watch(platformAdminSectionsViewModelProvider);
    final vm = ref.read(platformAdminSectionsViewModelProvider.notifier);
    // حالة القسم من المساحات + السماح معًا (مرآة الويب).
    final state = panel.workspaces.section == PanelSectionState.ready &&
            sections.allowlist.section == PanelSectionState.ready
        ? PanelSectionState.ready
        : panel.workspaces.section == PanelSectionState.comingSoon ||
                sections.allowlist.section == PanelSectionState.comingSoon
            ? PanelSectionState.comingSoon
            : panel.workspaces.section == PanelSectionState.error ||
                    sections.allowlist.section == PanelSectionState.error
                ? PanelSectionState.error
                : PanelSectionState.loading;
    return AdminPanelSection(
      title: l10n.platform_admin_excel_title,
      state: state,
      onRetry: () {
        ref.read(platformAdminViewModelProvider.notifier).load(force: true);
        vm.load();
      },
      childBuilder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.platform_admin_excel_intro,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          const _ExportCard(),
          const SizedBox(height: 18),
          const Divider(),
          const SizedBox(height: 12),
          const _ImportCard(),
        ],
      ),
    );
  }
}

class _ExportCard extends ConsumerStatefulWidget {
  const _ExportCard();

  @override
  ConsumerState<_ExportCard> createState() => _ExportCardState();
}

class _ExportCardState extends ConsumerState<_ExportCard> {
  bool _failed = false;

  Future<void> _export() async {
    final l10n = AppLocalizations.of(context);
    final workspaces =
        ref.read(platformAdminViewModelProvider).workspaces.value ?? const [];
    final built = excel.buildWorkspacesXlsxRows(workspaces, l10n);
    setState(() => _failed = false);
    final ok = await ref
        .read(platformAdminSectionsViewModelProvider.notifier)
        .shareExcelExport(
          fileName: 'workspaces-${excel.todayStamp()}.xlsx',
          sheetName: l10n.platform_admin_excel_sheet_workspaces,
          headers: built.headers,
          rows: built.rows,
          auditExport: true,
        );
    if (mounted) setState(() => _failed = !ok);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final workspaces =
        ref.watch(platformAdminViewModelProvider).workspaces.value;
    final sections = ref.watch(platformAdminSectionsViewModelProvider);
    final empty = (workspaces ?? const []).isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.platform_admin_excel_export_title,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        AppButton(
          label: l10n.platform_admin_excel_export_button,
          variant: AppButtonVariant.soft,
          icon: Icons.download_outlined,
          loading: sections.excelExporting,
          onPressed: empty || sections.excelExporting ? null : _export,
        ),
        if (empty) ...[
          const SizedBox(height: 6),
          Text(
            l10n.platform_admin_excel_export_empty,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        if (_failed) ...[
          const SizedBox(height: 8),
          FormError(message: l10n.platform_admin_excel_export_error),
        ],
      ],
    );
  }
}

class _ImportCard extends ConsumerWidget {
  const _ImportCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final sections = ref.watch(platformAdminSectionsViewModelProvider);
    final vm = ref.read(platformAdminSectionsViewModelProvider.notifier);
    final file = sections.excelFile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.platform_admin_excel_import_title,
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: l10n.platform_admin_excel_template_button,
                variant: AppButtonVariant.soft,
                icon: Icons.description_outlined,
                onPressed: sections.excelExporting
                    ? null
                    : () => vm.shareExcelExport(
                          fileName: 'allowlist-template.xlsx',
                          sheetName:
                              l10n.platform_admin_excel_sheet_allowlist,
                          headers: excel.allowlistTemplateHeaders(l10n),
                          rows: const [],
                          auditExport: false,
                        ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AppButton(
                label: l10n.platform_admin_excel_choose_file,
                variant: AppButtonVariant.soft,
                icon: Icons.upload_file_outlined,
                onPressed: vm.chooseExcelFile,
              ),
            ),
          ],
        ),
        if (sections.excelFileError != null) ...[
          const SizedBox(height: 10),
          FormError(
            message: _fileErrorText(l10n, sections.excelFileError!),
          ),
        ],
        if (file != null) ...[
          const SizedBox(height: 10),
          Text(
            l10n.platform_admin_excel_file_chosen(
              file.fileName,
              file.rawRows.length,
            ),
          ),
          if (sections.excelNoColumns) ...[
            const SizedBox(height: 8),
            FormError(message: l10n.platform_admin_excel_no_columns),
          ] else ...[
            const SizedBox(height: 10),
            AppButton(
              label: sections.excelImporting
                  ? l10n.platform_admin_excel_importing
                  : l10n.platform_admin_excel_import_run,
              loading: sections.excelImporting,
              onPressed:
                  sections.excelImporting ? null : vm.runExcelImport,
            ),
          ],
        ],
        if (sections.excelSummary != null) ...[
          const SizedBox(height: 14),
          _ImportSummary(summary: sections.excelSummary!),
        ],
      ],
    );
  }
}

/// نص خطأ ملف بمفتاحه — مفاتيح حرفية بلا بناء ديناميكي.
String _fileErrorText(AppLocalizations l10n, AdminExcelFileError error) {
  return switch (error.arbKey) {
    'platform_admin_excel_file_too_large' =>
      l10n.platform_admin_excel_file_too_large,
    'platform_admin_excel_file_too_many_rows' =>
      l10n.platform_admin_excel_file_too_many_rows(
        error.count ?? 0,
        error.max ?? 0,
      ),
    'platform_admin_excel_file_no_headers' =>
      l10n.platform_admin_excel_file_no_headers,
    'platform_admin_excel_file_no_sheet' =>
      l10n.platform_admin_excel_file_no_sheet,
    'platform_admin_excel_file_unsupported' =>
      l10n.platform_admin_excel_file_unsupported,
    'platform_admin_excel_export_error' =>
      l10n.platform_admin_excel_export_error,
    _ => l10n.platform_admin_excel_file_unreadable,
  };
}

class _ImportSummary extends StatelessWidget {
  const _ImportSummary({required this.summary});

  final AllowlistImportSummary summary;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.platform_admin_excel_summary_title,
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 6),
        Text(l10n.platform_admin_excel_summary_added(summary.added)),
        Text(
          l10n.platform_admin_excel_summary_duplicates(summary.duplicates),
        ),
        Text(l10n.platform_admin_excel_summary_invalid(summary.invalid)),
        Text(l10n.platform_admin_excel_summary_failed(summary.failed)),
        if (summary.details.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (final detail in summary.details)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${l10n.platform_admin_excel_row_label(detail.row)}: '
                '${_reasonText(l10n, detail)}',
                style: theme.textTheme.bodySmall,
              ),
            ),
        ],
      ],
    );
  }

  String _reasonText(
    AppLocalizations l10n,
    AllowlistImportDetail detail,
  ) {
    if (detail.status == AllowlistImportRowStatus.duplicate) {
      return l10n.platform_admin_excel_reason_duplicate;
    }
    if (detail.status == AllowlistImportRowStatus.failed) {
      return l10n.platform_admin_excel_reason_failed;
    }
    return switch (detail.reason) {
      AllowlistRowInvalidReason.badEmail =>
        l10n.platform_admin_excel_reason_bad_email,
      AllowlistRowInvalidReason.badPhone =>
        l10n.platform_admin_excel_reason_bad_phone,
      _ => l10n.platform_admin_excel_reason_no_contact,
    };
  }
}
