import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/backup/domain/backup_builders.dart';
import 'package:mister/features/backup/domain/models/backup.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_centre_excel.dart';
import 'package:mister/features/platform_admin/ui/widgets/admin_panel_section.dart';
import 'package:mister/features/platform_admin/ui/workspace_manager_view_model.dart';
import 'package:mister/features/students/import/domain/import_file_parser.dart';
import 'package:mister/features/students/import/domain/import_logic.dart';
import 'package:mister/features/students/import/ui/import_reason_l10n.dart';
import 'package:mister/l10n/app_localizations.dart';

/// بلوك إكسل المركز داخل إدارة المدرس — مرآة `CentreExcelBlock`
/// في الويب: اللقطة لا تُجلب إلا بزر صريح (الجلب يُسجَّل في
/// التدقيق)، ثم تصدير CSV لكل نوع بنفس تشكيل صفحة المدرس،
/// واستيراد طلاب بنفس ملف/تعيين أعمدة/قواعد استيراد المدرس عبر
/// نقطة دخول الأدمن الموثّقة. غياب 0117 = «قريبًا» مصممة.
class CentreExcelBlock extends ConsumerStatefulWidget {
  const CentreExcelBlock({
    required this.teacherId,
    required this.data,
    super.key,
  });

  final String teacherId;
  final WorkspaceManagerData data;

  @override
  ConsumerState<CentreExcelBlock> createState() => _CentreExcelBlockState();
}

class _CentreExcelBlockState extends ConsumerState<CentreExcelBlock> {
  ParsedImportFile? _file;
  List<ImportField?> _mapping = const [];
  String? _groupId;
  String? _fileErrorKey;

  WorkspaceManagerViewModel get _vm => ref.read(
    workspaceManagerViewModelProvider(widget.teacherId).notifier,
  );

  List<ClassifiedRow> _classified(CentreExportData centre) {
    final file = _file;
    if (file == null) return const [];
    final rows = rowsToStudents(file.rawRows, _mapping);
    final existing = [
      for (final s in centre.students)
        ExistingStudentKey(
          name: s['name']?.toString() ?? '',
          publicCode: s['public_code']?.toString() ?? '',
          phone: s['phone']?.toString(),
        ),
    ];
    return classifyRows(rows, existing);
  }

  Future<void> _pickFile() async {
    setState(() => _fileErrorKey = null);
    try {
      final parsed = await ref
          .read(adminExcelFileServiceProvider)
          .pickAndParseStudentFile();
      if (!mounted || parsed == null) return;
      setState(() {
        _file = parsed;
        _mapping = autoMapHeaders(parsed.headers);
      });
    } on ImportFileError catch (e) {
      if (!mounted) return;
      setState(() => _fileErrorKey = e.arbKey);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _fileErrorKey = 'platform_admin_centre_excel_error',
      );
    }
  }

  Future<void> _download(CsvKind kind, CentreExportData centre) async {
    final l10n = AppLocalizations.of(context);
    try {
      final csv = buildCentreCsv(l10n, centre, kind, now: DateTime.now());
      await ref
          .read(adminExcelFileServiceProvider)
          .shareCsv(fileName: csv.filename, content: csv.content);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _fileErrorKey = 'platform_admin_centre_excel_error',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final data = widget.data;
    return AdminPanelSection(
      title: l10n.platform_admin_centre_excel_title,
      state: data.centreRequested
          ? data.centre.section
          : PanelSectionState.ready,
      onRetry: _vm.loadCentre,
      comingSoonHint: l10n.platform_admin_centre_excel_coming_soon,
      childBuilder: (_) {
        final centre = data.centre.value;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.platform_admin_centre_excel_intro,
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (!data.centreRequested || centre == null)
              AppButton(
                label: l10n.platform_admin_centre_excel_load,
                onPressed: _vm.loadCentre,
              )
            else ...[
              Text(
                l10n.platform_admin_centre_excel_export_title,
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              for (final kind in CsvKind.values) ...[
                Row(
                  children: [
                    Expanded(child: Text(csvKindLabel(l10n, kind))),
                    Text(
                      l10n.platform_admin_centre_excel_rows(
                        centreExportCounts(centre)[kind] ?? 0,
                      ),
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(width: 8),
                    AppButton(
                      label: l10n.platform_admin_centre_excel_download,
                      variant: AppButtonVariant.soft,
                      onPressed: () => _download(kind, centre),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              const Divider(height: 24),
              Text(
                l10n.platform_admin_centre_excel_import_title,
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 4),
              Text(
                l10n.platform_admin_centre_excel_import_intro,
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              AppSelectField<String?>(
                label: l10n.platform_admin_centre_excel_group_label,
                value: _groupId,
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(l10n.platform_admin_centre_excel_no_group),
                  ),
                  for (final g in centre.groups)
                    DropdownMenuItem<String?>(
                      value: g.id,
                      child: Text(g.name),
                    ),
                ],
                onChanged: (v) => setState(() => _groupId = v),
              ),
              const SizedBox(height: 12),
              AppButton(
                label: l10n.platform_admin_excel_choose_file,
                variant: AppButtonVariant.soft,
                onPressed: data.centreImporting ? null : _pickFile,
              ),
              if (_fileErrorKey != null) ...[
                const SizedBox(height: 8),
                FormError(message: localizeErrorKey(l10n, _fileErrorKey!)),
              ],
              if (_file != null) ..._importPreview(l10n, theme, centre),
              if (data.centreImportError != null) ...[
                const SizedBox(height: 8),
                FormError(
                  message: localizeErrorKey(l10n, data.centreImportError!),
                ),
              ],
              if (data.centreImportResult != null) ...[
                const SizedBox(height: 12),
                _resultSummary(l10n, theme),
              ],
            ],
          ],
        );
      },
    );
  }

  List<Widget> _importPreview(
    AppLocalizations l10n,
    ThemeData theme,
    CentreExportData centre,
  ) {
    final file = _file!;
    final hasName = _mapping.contains(ImportField.name);
    final classified = hasName ? _classified(centre) : const <ClassifiedRow>[];
    final ready = classified
        .where((c) => c.status == ImportRowStatus.ready)
        .length;
    final duplicates = classified
        .where((c) => c.status == ImportRowStatus.duplicate)
        .length;
    final errors = classified
        .where((c) => c.status == ImportRowStatus.error)
        .length;
    return [
      const SizedBox(height: 12),
      Text(
        l10n.platform_admin_excel_file_chosen(
          file.fileName,
          file.rawRows.length,
        ),
        style: theme.textTheme.bodySmall,
      ),
      const SizedBox(height: 12),
      Text(
        l10n.students_import_mapping_title,
        style: theme.textTheme.titleSmall,
      ),
      for (var i = 0; i < file.headers.length; i++) ...[
        const SizedBox(height: 8),
        AppSelectField<ImportField?>(
          label: file.headers[i].isEmpty
              ? l10n.students_import_column_fallback('${i + 1}')
              : file.headers[i],
          value: i < _mapping.length ? _mapping[i] : null,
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
          onChanged: (v) => setState(() {
            final next = [..._mapping];
            while (next.length <= i) {
              next.add(null);
            }
            // حقل واحد لكل عمود: إلغاء أي ربط سابق لنفس الحقل.
            if (v != null) {
              for (var j = 0; j < next.length; j++) {
                if (j != i && next[j] == v) next[j] = null;
              }
            }
            next[i] = v;
            _mapping = next;
          }),
        ),
      ],
      const SizedBox(height: 12),
      if (!hasName)
        FormError(message: l10n.students_import_no_name_column_error)
      else ...[
        Text(
          l10n.platform_admin_centre_excel_preview(
            ready,
            duplicates,
            errors,
          ),
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 8),
        if (ready == 0)
          Text(
            l10n.platform_admin_centre_excel_no_ready,
            style: theme.textTheme.bodySmall,
          )
        else
          AppButton(
            label: widget.data.centreImporting
                ? l10n.platform_admin_excel_importing
                : l10n.platform_admin_centre_excel_run,
            loading: widget.data.centreImporting,
            onPressed: widget.data.centreImporting
                ? null
                : () => _vm.importCentreStudents(
                    classified: classified,
                    groupId: _groupId,
                    guardianNameFor: (first) =>
                        l10n.students_imp_api_guardian_default(first),
                  ),
          ),
      ],
    ];
  }

  Widget _resultSummary(AppLocalizations l10n, ThemeData theme) {
    final result = widget.data.centreImportResult!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          [
            l10n.platform_admin_centre_excel_summary_created(result.created),
            l10n.platform_admin_centre_excel_summary_skipped(result.skipped),
            l10n.platform_admin_centre_excel_summary_failed(result.failed),
            l10n.platform_admin_centre_excel_summary_enrolled(
              result.enrolled,
            ),
          ].join(' · '),
          style: theme.textTheme.bodyMedium,
        ),
        for (final line in result.errors.take(5)) ...[
          const SizedBox(height: 4),
          Text(
            '${line.rowNumber} — ${line.name}: '
            '${localizeImportReason(l10n, line.reason)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
      ],
    );
  }
}
