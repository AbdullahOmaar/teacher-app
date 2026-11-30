import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/backup/domain/backup_builders.dart';
import 'package:mister/features/backup/domain/models/backup.dart';
import 'package:mister/features/backup/domain/models/backup_import.dart';
import 'package:mister/features/backup/ui/backup_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// ترجمة خطأ تحقق واحد — الثلاثة ذات البارامترات تُحلّ هنا مباشرة
/// (ترتيب بارامترات `version_too_new` المولَّد أبجدي: supported ثم
/// version)؛ والثمانية البسيطة عبر `localizeErrorKey` (مغطاة في
/// خريطة `localizeAppError` منذ F3-T3 — بلا سقوط للاحتياطي العام).
String localizeBackupValidationError(
  AppLocalizations l10n,
  BackupValidationError error,
) {
  return switch (error.arbKey) {
    'settings_settings_api_backup_version_too_new' =>
      l10n.settings_settings_api_backup_version_too_new(
        error.supported.toString(),
        error.version.toString(),
      ),
    'settings_settings_api_backup_section_not_list' =>
      l10n.settings_settings_api_backup_section_not_list(
        backupTableLabel(l10n, error.tableKey ?? ''),
      ),
    'settings_settings_api_backup_section_bad_rows' =>
      l10n.settings_settings_api_backup_section_bad_rows(
        backupTableLabel(l10n, error.tableKey ?? ''),
      ),
    _ => localizeErrorKey(l10n, error.arbKey),
  };
}

/// بطاقة الاستعادة — عقود فيز 3 v3.2 §9-2 (F3-T3).
///
/// مرآة بطاقة الاستعادة الثالثة في `BackupPage.tsx` حرفيًا: مقدمة
/// (3 أجزاء) + اختيار ملف JSON أو لصق نصه + تحقق جاف قبل أي كتابة
/// + ملخص ما قبل الاستيراد (عدّادات + ملاحظة الحساب الآخر) +
/// تأكيد صريح بزر خطر مزدوج + تقرير الاستيراد (مستورَد/متخطى/
/// فاشل/إعدادات + عيّنات أخطاء + ملاحظة التحديث التلقائي).
///
/// حقل اللصق مملوك للبطاقة عبر `TextEditingController` (نمط
/// `DeleteAccountSection` في الإعدادات)؛ و`ref.listen` يمسحه عند
/// نجاح الاستيراد فقط (مرآة مسح اللصق بعد النجاح في الويب).
/// أي إدخال جديد يمسح التقرير والتأكيد في الفيوموديل — لا في البطاقة.
class BackupRestoreCard extends ConsumerStatefulWidget {
  const BackupRestoreCard({super.key});

  @override
  ConsumerState<BackupRestoreCard> createState() => _BackupRestoreCardState();
}

class _BackupRestoreCardState extends ConsumerState<BackupRestoreCard> {
  final _pasteController = TextEditingController();
  bool _pasteEmpty = true;

  @override
  void initState() {
    super.initState();
    _pasteController.addListener(_onPasteChanged);
  }

  void _onPasteChanged() {
    final empty = _pasteController.text.trim().isEmpty;
    if (empty != _pasteEmpty) setState(() => _pasteEmpty = empty);
  }

  @override
  void dispose() {
    _pasteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    final state = ref.watch(backupViewModelProvider);
    final notifier = ref.read(backupViewModelProvider.notifier);

    // مسح اللصق عند نجاح الاستيراد (مرآة الويب) — لا عند الفحص.
    ref.listen<BackupState>(backupViewModelProvider, (previous, next) {
      if (next.restoreReport != null && previous?.restoreReport == null) {
        _pasteController.clear();
      }
    });

    final validation = state.restoreValidation;
    final report = state.restoreReport;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _RestoreSectionTitle(
            icon: Icons.restore_outlined,
            title: l10n.settings_backup_restore_title,
          ),
          const SizedBox(height: 8),
          // المقدمة — 3 أجزاء كما في الويب (`pre` + `bold` + `post`).
          RichText(
            text: TextSpan(
              style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
              children: [
                TextSpan(text: l10n.settings_restore_intro_pre),
                TextSpan(
                  text: l10n.settings_restore_intro_bold,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                TextSpan(text: l10n.settings_restore_intro_post),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // اختيار ملف — `file_picker` (مرآة `accept=".json"` في الويب).
          AppButton(
            label: l10n.settings_backup_choose_file,
            icon: Icons.upload_file_outlined,
            variant: AppButtonVariant.soft,
            full: true,
            onPressed: state.restoreBusy ? null : notifier.pickRestoreFile,
          ),
          const SizedBox(height: 12),
          // لصق النص — الاتجاه `ltr` حرفيًا كما في الويب (`dir="ltr"`)؛
          // والتلميح عيّنة صيغة (كود لا نص مترجم — مرآة الويب حرفيًا).
          AppField(
            label: l10n.settings_backup_paste_label,
            child: TextField(
              controller: _pasteController,
              textDirection: TextDirection.ltr,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: '{"format": "teacher-app-backup",...}',
              ),
            ),
          ),
          const SizedBox(height: 12),
          AppButton(
            label: l10n.settings_backup_check_pasted,
            variant: AppButtonVariant.soft,
            full: true,
            onPressed: (_pasteEmpty || state.restoreBusy)
                ? null
                : () => notifier.checkPastedRestore(_pasteController.text),
          ),
          // أخطاء التحقق — صندوق أحمر بسطر أيقونة لكل خطأ (الويب).
          if (validation != null && !validation.ok) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.badSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final error in validation.errors)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.error_outline,
                            size: 18,
                            color: colors.badText,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              localizeBackupValidationError(l10n, error),
                              style: TextStyle(
                                fontSize: 13.5,
                                height: 1.6,
                                color: colors.badText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
          // ملخص ما قبل الاستيراد — النسخة سليمة + العدّادات + التأكيد.
          if (validation != null && validation.ok) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.soft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.check_circle_outline,
                        size: 20,
                        color: colors.okText,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          // `settings_backup_valid` ينتهي بـ«صُدّرت»
                          // والتاريخ يُلحَق بعده كما في الويب؛ وملاحظة
                          // الحساب الآخر معلوماتية فقط (تصحيح v3.2).
                          l10n.settings_backup_valid(
                                validation.version.toString(),
                              ) +
                              (validation.exportedAt == null
                                  ? ''
                                  : ' ${formatFullDate(l10n, validation.exportedAt!)}') +
                              (state.restoreFromOther
                                  ? l10n.settings_backup_from_other
                                  : ''),
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // جدول العدّادات — الجداول ذات الصفوف فقط + صف
                  // الإعدادات (عدده 1) كما في الويب.
                  for (final spec in backupTables)
                    if ((validation.counts[spec.key] ?? 0) > 0)
                      _CountRow(
                        label: backupTableLabel(l10n, spec.key),
                        value: l10n.settings_backup_row_count(
                          validation.counts[spec.key]!,
                        ),
                      ),
                  if (validation.hasSettings)
                    _CountRow(
                      label: l10n.settings_backup_settings_row,
                      value: l10n.settings_backup_row_count(1),
                    ),
                  const SizedBox(height: 12),
                  // تأكيد صريح بزر خطر مزدوج (مرآة الويب): الضغطة
                  // الأولى تسلّح، والثانية تنفّذ؛ والإلغاء يفكّ التسليح.
                  if (state.restoreConfirming)
                    Row(
                      children: [
                        Expanded(
                          child: AppButton(
                            label: state.restoreBusy
                                ? l10n.settings_importing
                                : l10n.settings_backup_import_confirm,
                            variant: AppButtonVariant.danger,
                            onPressed: state.restoreBusy
                                ? null
                                : notifier.importBackup,
                          ),
                        ),
                        const SizedBox(width: 8),
                        AppButton(
                          label: l10n.settings_cancel,
                          variant: AppButtonVariant.ghost,
                          onPressed: state.restoreBusy
                              ? null
                              : notifier.disarmRestoreConfirm,
                        ),
                      ],
                    )
                  else
                    AppButton(
                      label: l10n.settings_backup_import_action,
                      full: true,
                      onPressed:
                          state.restoreBusy ? null : notifier.armRestoreConfirm,
                    ),
                ],
              ),
            ),
          ],
          // خطأ الاستيراد الكلي (فشل التنفيذ لا التحقق).
          if (state.restoreErrorKey != null) ...[
            const SizedBox(height: 12),
            FormError(
              message: localizeAppError(
                l10n,
                AppError(
                  kind: AppErrorKind.unknown,
                  arbKey: state.restoreErrorKey!,
                ),
              ),
            ),
          ],
          // تقرير الاستيراد — السطر العريض + الصفوف النشطة +
          // عيّنات الأخطاء + ملاحظة التحديث التلقائي (الويب).
          if (report != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.soft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.settings_backup_report_summary(
                          report.totalImported.toString(),
                          report.totalSkipped.toString(),
                        ) +
                        (report.totalFailed > 0
                            ? l10n.settings_backup_report_failed(
                                report.totalFailed,
                              )
                            : '') +
                        (report.settingsUpdated
                            ? l10n.settings_backup_report_settings
                            : ''),
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  for (final row in report.tables)
                    if (row.imported + row.skipped + row.failed > 0)
                      _CountRow(
                        label: backupTableLabel(l10n, row.key),
                        value: l10n.settings_backup_row_counts(
                              row.imported.toString(),
                              row.skipped.toString(),
                            ) +
                            (row.failed > 0
                                ? l10n.settings_backup_row_failed(
                                    row.failed.toString(),
                                  )
                                : ''),
                      ),
                  if (report.errorSamples.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: colors.badSoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final sample in report.errorSamples)
                            Text(
                              '${backupTableLabel(l10n, sample.tableKey)}: '
                              '${localizeErrorKey(l10n, sample.errorKey)}',
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.6,
                                color: colors.badText,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    l10n.settings_backup_imported_note,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: colors.muted),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// عنوان قسم بأيقونة — نفس نمط `_SectionTitle` في `backup_view.dart`
/// (خاص بذلك الملف فأُعيد هنا للبطاقة).
class _RestoreSectionTitle extends StatelessWidget {
  const _RestoreSectionTitle({required this.icon, required this.title});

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

/// صف عدّاد — تسمية يمينًا (start) + قيمة يسارًا (end) في الاتجاهين.
class _CountRow extends StatelessWidget {
  const _CountRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
          const SizedBox(width: 8),
          Text(
            value,
            style: theme.textTheme.bodyMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
