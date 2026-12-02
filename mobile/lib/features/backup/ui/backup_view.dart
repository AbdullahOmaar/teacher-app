import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/backup/domain/backup_builders.dart';
import 'package:mister/features/backup/domain/models/backup.dart';
import 'package:mister/features/backup/ui/backup_restore_card.dart';
import 'package:mister/features/backup/ui/backup_view_model.dart';
import 'package:mister/features/students/import/ui/quick_import_card.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة النسخ الاحتياطي `/backup` — عقود فيز 2 v2.3 (F2-T6) +
/// عقود فيز 3 v3.2 §9-2 (F3-T3).
///
/// مرآة `BackupPage.tsx` + `ExportPage.tsx` (بطاقة CSV) في الويب:
/// بطاقة الحالة (آخر تصدير + تنبيه ≥ 30 يومًا) + بطاقة عمل النسخة
/// (فقرة المحتوى المدمجة + ملاحظة الإثباتات + زر التنزيل) + بطاقة
/// تصدير CSV (الأنواع الستة) + بطاقة الاستعادة (F3-T3).
///
/// والمسار في الإعدادات لا في «المزيد» — التطبيق بلا صفحة «المزيد»
/// أصلًا (الملحق أ: 4 تبويبات فقط).
class BackupView extends ConsumerWidget {
  const BackupView({super.key});

  IconData _kindIcon(CsvKind kind) => switch (kind) {
        CsvKind.students => Icons.people_outline,
        CsvKind.invoices => Icons.receipt_long_outlined,
        CsvKind.payments => Icons.payments_outlined,
        CsvKind.attendance => Icons.event_available_outlined,
        CsvKind.scores => Icons.note_alt_outlined,
        CsvKind.expenses => Icons.calculate_outlined,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(backupViewModelProvider);
    final notifier = ref.read(backupViewModelProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settings_backup),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: l10n.shell_back,
          onPressed: () => context.pop(),
        ),
      ),
      body: switch (state.overview) {
        UiLoading<BackupOverview>() ||
        UiInitial<BackupOverview>() =>
          const LoadingState(),
        UiError<BackupOverview>(:final error) => Center(
            child: ErrorState(
              message: localizeAppError(l10n, error),
              onRetry: notifier.load,
            ),
          ),
        UiData<BackupOverview>(:final value) when !value.isOwner => Center(
            child: EmptyState(
              icon: Icons.lock_outline,
              title: l10n.settings_backup_owner_only_title,
              hint: l10n.settings_backup_owner_only_body,
            ),
          ),
        UiData<BackupOverview>(:final value) => _BackupContent(
            state: state,
            lastExportAt: value.lastExportAt,
            due: backupIsDue(value.lastExportAt, ref.read(nowProvider)()),
            onDownloadJson:
                state.busy || state.restoreBusy ? null : notifier.downloadJson,
            onExportCsv: state.busy || state.restoreBusy
                ? null
                : (kind) => notifier.exportCsv(kind),
            kindIcon: _kindIcon,
          ),
      },
    );
  }
}

class _BackupContent extends StatelessWidget {
  const _BackupContent({
    required this.state,
    required this.lastExportAt,
    required this.due,
    required this.onDownloadJson,
    required this.onExportCsv,
    required this.kindIcon,
  });

  final BackupState state;
  final DateTime? lastExportAt;

  /// النسخة مستحقة (لا تصدير أو ≥ 30 يومًا) — تُحسَب في الـView من
  /// `nowProvider` القابل للحقن حتى تبقى اللقطات حتمية.
  final bool due;
  final VoidCallback? onDownloadJson;
  final void Function(CsvKind kind)? onExportCsv;
  final IconData Function(CsvKind kind) kindIcon;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    final jsonSuccess = state.success != null && state.success!.kind == null;
    final csvSuccess = state.success?.kind;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // بطاقة الحالة — `BackupPage`: آخر تصدير + تنبيه الاستحقاق.
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SectionTitle(
                  icon: Icons.backup_outlined,
                  title: l10n.settings_backup_status_title,
                ),
                const SizedBox(height: 8),
                Text(
                  lastExportAt == null
                      ? l10n.settings_backup_no_export
                      : l10n.settings_backup_last_export(
                          formatFullDate(l10n, lastExportAt!),
                        ),
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 8),
                if (due)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colors.warnSoft,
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
                            l10n.settings_backup_due_warn,
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.6,
                              fontWeight: FontWeight.w600,
                              color: colors.warnText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Text(
                    l10n.settings_backup_fresh,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: colors.muted),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // بطاقة عمل النسخة — `BackupPage`: مقدمة + الجداول + زر التنزيل.
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SectionTitle(
                  icon: Icons.download_outlined,
                  title: l10n.settings_backup_create_title,
                ),
                const SizedBox(height: 8),
                // عقد §8-7 (ملحق v2.3): `settings_backup_contents`
                // يدمج مقدمة المحتوى + الاستثناءات — معامل `{tables}`
                // بدل مبدّل الجداول؛ فلا قائمة مطوية هنا.
                Text(
                  l10n.settings_backup_contents(
                    backupTables
                        .map((spec) => backupTableLabel(l10n, spec.key))
                        .join(l10n.settings_join_separator),
                  ),
                  style:
                      theme.textTheme.bodySmall?.copyWith(color: colors.muted),
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.settings_backup_proofs_note,
                  style:
                      theme.textTheme.bodySmall?.copyWith(color: colors.muted),
                ),
                if (jsonSuccess) ...[
                  const SizedBox(height: 12),
                  _SuccessNote(
                    text: l10n.settings_backup_downloaded(
                      state.success!.filename,
                      state.success!.rowCount.toString(),
                      state.success!.tableCount.toString(),
                    ),
                  ),
                ],
                if (state.errorKey != null && state.errorKind == null) ...[
                  const SizedBox(height: 12),
                  FormError(
                    message: localizeAppError(
                      l10n,
                      AppError(
                        kind: AppErrorKind.unknown,
                        arbKey: state.errorKey!,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                AppButton(
                  label: state.busy && state.busyKind == null
                      ? l10n.settings_backup_preparing
                      : l10n.settings_backup_create_action,
                  icon: Icons.backup_outlined,
                  full: true,
                  onPressed: onDownloadJson,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // بطاقة تصدير CSV — `ExportPage`: الأنواع الستة.
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SectionTitle(
                  icon: Icons.file_upload_outlined,
                  title: l10n.settings_export_csv_title,
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.settings_export_csv_intro,
                  style:
                      theme.textTheme.bodySmall?.copyWith(color: colors.muted),
                ),
                if (csvSuccess != null) ...[
                  const SizedBox(height: 12),
                  _SuccessNote(
                    text: l10n.settings_export_downloaded(
                      state.success!.filename,
                      csvKindLabel(l10n, csvSuccess),
                      state.success!.rowCount.toString(),
                    ),
                  ),
                ],
                if (state.errorKey != null && state.errorKind != null) ...[
                  const SizedBox(height: 12),
                  FormError(
                    message: localizeAppError(
                      l10n,
                      AppError(
                        kind: AppErrorKind.unknown,
                        arbKey: state.errorKey!,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                for (final kind in CsvKind.values) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: colors.soft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            kindIcon(kind),
                            size: 24,
                            color: colors.primary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                csvKindLabel(l10n, kind),
                                style: theme.textTheme.bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                              Text(
                                csvKindHint(l10n, kind),
                                style: theme.textTheme.bodySmall
                                    ?.copyWith(color: colors.muted),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        AppButton(
                          label: state.busyKind == kind
                              ? l10n.settings_export_preparing
                              : l10n.settings_download,
                          variant: AppButtonVariant.soft,
                          onPressed: onExportCsv == null
                              ? null
                              : () => onExportCsv!(kind),
                        ),
                      ],
                    ),
                  ),
                  if (kind != CsvKind.values.last)
                    Divider(height: 1, color: colors.border),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          // بطاقة الاستعادة — `BackupPage` (F3-T3 — عقود v3.2 §9-2):
          // اختيار ملف أو لصق + تحقق + ملخص + تأكيد + تقرير.
          const BackupRestoreCard(),
          const SizedBox(height: 12),
          // F3-T16 — الاستيراد النصي السريع + فتح استيراد الملف
          // (عقود v3.10 §9-12 هـ — مرآة قسمَي `ExportPage` في
          // الويب؛ الشاشة بيت التصدير والاستيراد على الموبايل).
          const QuickImportCard(),
        ],
      ),
    );
  }
}

/// عنوان قسم بأيقونة — نمط عناوين بطاقات `BackupPage` في الويب.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 22, color: colors.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

/// رسالة نجاح تصدير داخل البطاقة — خلفية `--soft` كما في الويب.
class _SuccessNote extends StatelessWidget {
  const _SuccessNote({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.soft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: theme.textTheme.bodyMedium,
      ),
    );
  }
}
