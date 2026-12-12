import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/features/export/data/export_repository.dart';
import 'package:mister/features/export/domain/csv_tables.dart';
import 'package:mister/features/export/ui/export_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// «تصدير واستيراد» — مرآة `src/features/settings/ExportPage.tsx`:
/// أربع بطاقات بالترتيب: تصدير CSV (ستة جداول) · استيراد سريع من نص ·
/// استيراد من ملف · النسخة الاحتياطية. للمالك فقط.
///
/// الفرق الوحيد عن الويب مقصود: الويب ينزّل الملف من المتصفح، والتطبيق
/// يمرّره إلى ورقة المشاركة (`share_plus`). نص الزر يبقى «تنزيل» كما
/// الويب — قرار المالك ٣:٤٤ م.
class ExportView extends ConsumerStatefulWidget {
  const ExportView({super.key});

  @override
  ConsumerState<ExportView> createState() => _ExportViewState();
}

class _ExportViewState extends ConsumerState<ExportView> {
  final _importController = TextEditingController();

  @override
  void dispose() {
    _importController.dispose();
    super.dispose();
  }

  ExportLabels _labels(AppLocalizations l10n) => ExportLabels(
        code: l10n.export_settingsApiColCode,
        name: l10n.export_settingsApiColName,
        grade: l10n.export_settingsApiColGrade,
        school: l10n.export_settingsApiColSchool,
        studentPhone: l10n.export_settingsApiColStudentPhone,
        guardian: l10n.export_settingsApiColGuardian,
        guardianPhone: l10n.export_settingsApiColGuardianPhone,
        groups: l10n.export_settingsApiColGroups,
        status: l10n.export_settingsApiColStatus,
        levelNote: l10n.export_settingsApiColLevelNote,
        month: l10n.export_settingsApiColMonth,
        student: l10n.export_settingsApiColStudent,
        group: l10n.export_settingsApiColGroup,
        total: l10n.export_settingsApiColTotal,
        paid: l10n.export_settingsApiColPaid,
        balance: l10n.export_settingsApiColBalance,
        date: l10n.export_settingsApiColDate,
        receiptNo: l10n.export_settingsApiColReceiptNo,
        amount: l10n.export_settingsApiColAmount,
        method: l10n.export_settingsApiColMethod,
        exam: l10n.export_settingsApiColExam,
        score: l10n.export_settingsApiColScore,
        maxScore: l10n.export_settingsApiColMaxScore,
        pct: l10n.export_settingsApiColPct,
        category: l10n.export_settingsApiColCategory,
        note: l10n.export_settingsApiColNote,
        studentActive: l10n.export_settingsApiStudentActive,
        studentPaused: l10n.export_settingsApiStudentPaused,
        joinSeparator: l10n.export_joinSeparator,
      );

  String _methodLabel(AppLocalizations l10n, String? method) =>
      switch (method) {
        'cash' => l10n.invoices_api_method_cash,
        'vodafone' => l10n.invoices_api_method_vodafone,
        'instapay' => l10n.invoices_api_method_instapay,
        'bank' => l10n.invoices_api_method_bank,
        _ => method ?? '',
      };

  String _statusLabel(AppLocalizations l10n, String? status) =>
      switch (status) {
        'p' => l10n.attendance_status_present,
        'a' => l10n.attendance_status_absent,
        'l' => l10n.attendance_status_late,
        'm' => l10n.attendance_status_makeup,
        _ => status ?? '',
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final owner = ref.watch(exportIsOwnerProvider);
    final state = ref.watch(exportViewModelProvider);
    final vm = ref.read(exportViewModelProvider.notifier);

    // بلا Scaffold ولا AppBar: الشاشة تعيش داخل القشرة (تبويب «المزيد»)،
    // والقشرة هي اللي ترسم الشريط العلوي — شريط مزدوج كان بيطلع لو
    // رسمنا شريطاً هنا.
    return owner.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => _OwnerOnlyCard(
        title: l10n.export_exportOwnerOnlyTitle,
        body: l10n.export_exportOwnerOnlyBody,
      ),
      data: (isOwner) => isOwner
          ? ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _CardTitle(
                        icon: Icons.file_upload_outlined,
                        text: l10n.export_exportCsvTitle,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l10n.export_exportCsvIntro,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.6,
                          color: colors.muted,
                        ),
                      ),
                      if (state.message != null) ...[
                        const SizedBox(height: 12),
                        _Notice(text: state.message!),
                      ],
                      if (state.errorKind != null) ...[
                        const SizedBox(height: 12),
                        _Notice(
                          text: l10n.export_exportCreateFailed,
                          danger: true,
                        ),
                      ],
                      const SizedBox(height: 8),
                      for (final kind in CsvKind.values)
                        _KindRow(
                          kind: kind,
                          label: _kindLabel(l10n, kind),
                          busy: state.busyKind == kind,
                          onDownload: () => vm.exportCsv(
                            kind,
                            _labels(l10n),
                            _kindLabel(l10n, kind),
                            (m) => _methodLabel(l10n, m),
                            (s) => _statusLabel(l10n, s),
                            l10n,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _CardTitle(
                        icon: Icons.file_download_outlined,
                        text: l10n.export_quickImportTitle,
                      ),
                      const SizedBox(height: 6),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: '${l10n.export_quickIntroPre} '),
                            TextSpan(
                              text: l10n.export_quickIntroFormat,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            TextSpan(text: ' ${l10n.export_quickIntroPost}'),
                          ],
                        ),
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.6,
                          color: colors.muted,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        l10n.export_quickImportListLabel,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: colors.text,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _importController,
                        maxLines: 6,
                        minLines: 4,
                        textDirection: TextDirection.rtl,
                        decoration: InputDecoration(
                          hintText: l10n.export_quickImportPlaceholder,
                          border: const OutlineInputBorder(),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      if (state.importMessage != null) ...[
                        const SizedBox(height: 10),
                        _Notice(text: state.importMessage!),
                      ],
                      if (state.importErrors.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        for (final e in state.importErrors)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 2),
                            child: Text(
                              e,
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.badText,
                              ),
                            ),
                          ),
                      ],
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: state.importing ||
                                  _importController.text.trim().isEmpty
                              ? null
                              : () => vm.quickImport(
                                    _importController.text,
                                    l10n,
                                  ),
                          child: Text(
                            state.importing
                                ? l10n.export_importing
                                : l10n.export_quickImportAction,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _CardTitle(
                        icon: Icons.table_chart_outlined,
                        text: l10n.export_fileImportTitle,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.export_fileImportIntro,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.6,
                          color: colors.muted,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: () => context.push('/students/import'),
                          child: Text(l10n.export_fileImportOpen),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _CardTitle(
                        icon: Icons.storage_outlined,
                        text: l10n.export_backupCardTitle,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.export_backupCardBody,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.6,
                          color: colors.muted,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: () => context.push('/backup'),
                          child: Text(l10n.export_backupCardAction),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            )
          : _OwnerOnlyCard(
              title: l10n.export_exportOwnerOnlyTitle,
              body: l10n.export_exportOwnerOnlyBody,
            ),
    );
  }

  String _kindLabel(AppLocalizations l10n, CsvKind kind) => switch (kind) {
        CsvKind.students => l10n.export_settingsApiCsvStudentsLabel,
        CsvKind.invoices => l10n.export_common_invoices,
        CsvKind.payments => l10n.export_settingsApiCsvPaymentsLabel,
        CsvKind.attendance => l10n.export_settingsApiCsvAttendanceLabel,
        CsvKind.scores => l10n.export_settingsApiCsvScoresLabel,
        CsvKind.expenses => l10n.export_settingsApiCsvExpensesLabel,
      };
}

String _kindHint(AppLocalizations l10n, CsvKind kind) => switch (kind) {
      CsvKind.students => l10n.export_settingsApiCsvStudentsHint,
      CsvKind.invoices => l10n.export_settingsApiCsvInvoicesHint,
      CsvKind.payments => l10n.export_settingsApiCsvPaymentsHint,
      CsvKind.attendance => l10n.export_settingsApiCsvAttendanceHint,
      CsvKind.scores => l10n.export_settingsApiCsvScoresHint,
      CsvKind.expenses => l10n.export_settingsApiCsvExpensesHint,
    };

IconData _kindIcon(CsvKind kind) => switch (kind) {
      CsvKind.students => Icons.people_outline,
      CsvKind.invoices => Icons.receipt_long_outlined,
      CsvKind.payments => Icons.payments_outlined,
      CsvKind.attendance => Icons.event_available_outlined,
      CsvKind.scores => Icons.edit_note_outlined,
      CsvKind.expenses => Icons.calculate_outlined,
    };

class _KindRow extends StatelessWidget {
  const _KindRow({
    required this.kind,
    required this.label,
    required this.busy,
    required this.onDownload,
  });

  final CsvKind kind;
  final String label;
  final bool busy;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colors.soft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(_kindIcon(kind), size: 22, color: colors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: colors.text,
                  ),
                ),
                Text(
                  _kindHint(l10n, kind),
                  style: TextStyle(fontSize: 12, color: colors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: busy ? null : onDownload,
            child: Text(
              busy ? l10n.export_exportPreparing : l10n.export_download,
            ),
          ),
        ],
      ),
    );
  }
}

class _CardTitle extends StatelessWidget {
  const _CardTitle({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Row(
      children: [
        Icon(icon, size: 22, color: colors.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: colors.text,
            ),
          ),
        ),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text, this.danger = false});

  final String text;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: danger ? colors.bad.withValues(alpha: 0.08) : colors.soft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13.5,
          height: 1.6,
          color: danger ? colors.badText : colors.text,
        ),
      ),
    );
  }
}

class _OwnerOnlyCard extends StatelessWidget {
  const _OwnerOnlyCard({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: AppCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_outline, size: 32, color: colors.muted),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: colors.text,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                body,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.6,
                  color: colors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
