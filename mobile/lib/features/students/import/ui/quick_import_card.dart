import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/features/students/import/ui/import_reason_l10n.dart';
import 'package:mister/features/students/import/ui/quick_import_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// بطاقة «استيراد طلاب سريع» + بطاقة فتح استيراد الملف — مرآة
/// قسمَي `ExportPage` في الويب، تعيشان في شاشة التصدير والنسخ
/// الاحتياطي (بيت التصدير والاستيراد على الموبايل). الاستيراد
/// النصي: سطر «الاسم, الموبايل, اسم المجموعة» — مطابقة مجموعة
/// باحتواء متبادل وإلا أول مجموعة، والحفظ عبر نفس عقد الـbulk.
class QuickImportCard extends ConsumerStatefulWidget {
  const QuickImportCard({super.key});

  @override
  ConsumerState<QuickImportCard> createState() => _QuickImportCardState();
}

class _QuickImportCardState extends ConsumerState<QuickImportCard> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final state = ref.watch(quickImportViewModelProvider);
    final vm = ref.read(quickImportViewModelProvider.notifier);
    final result = state.result;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.file_download_outlined,
                      size: 22, color: colors.primary,),
                  const SizedBox(width: 8),
                  Text(
                    l10n.settings_quick_import_title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: l10n.settings_quick_import_list_label,
                controller: _controller,
                hint: l10n.settings_quick_import_placeholder,
                maxLines: 6,
              ),
              const SizedBox(height: 12),
              AppButton(
                label: state.importing
                    ? l10n.settings_importing
                    : l10n.settings_quick_import_action,
                loading: state.importing,
                onPressed: state.importing
                    ? null
                    : () => vm.run(
                          _controller.text,
                          guardianNameFor:
                              l10n.settings_settings_api_guardian_default,
                        ),
              ),
              if (state.failed) ...[
                const SizedBox(height: 12),
                Text(
                  l10n.settings_import_failed,
                  style: TextStyle(color: colors.badText, fontSize: 13.5),
                ),
              ],
              if (result != null) ...[
                const SizedBox(height: 12),
                Text(
                  [
                    l10n.settings_import_created(result.created),
                    if (result.enrolled > 0)
                      l10n.settings_import_enrolled(result.enrolled),
                    if (result.skippedLines > 0)
                      l10n.settings_import_skipped(result.skippedLines),
                    if (result.errors.isNotEmpty)
                      l10n.settings_import_failed_lines(result.errors.length),
                  ].join(' — '),
                  style: TextStyle(
                    color: colors.okText,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    height: 1.8,
                  ),
                ),
                for (final e in result.errors)
                  Text(
                    l10n.settings_settings_api_quick_import_line_error(
                      localizeImportReason(l10n, e.reason),
                      e.name,
                    ),
                    style: TextStyle(
                      color: colors.badText,
                      fontSize: 12.5,
                      height: 1.8,
                    ),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.upload_file_outlined,
                      size: 22, color: colors.primary,),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.settings_file_import_title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                l10n.settings_file_import_intro,
                style:
                    TextStyle(color: colors.muted, fontSize: 13.5, height: 1.8),
              ),
              const SizedBox(height: 12),
              AppButton(
                label: l10n.settings_file_import_open,
                variant: AppButtonVariant.soft,
                onPressed: () => context.push('/students/import'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
