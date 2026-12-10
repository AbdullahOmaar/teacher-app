import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/portal/domain/portal_manage_rules.dart';
import 'package:mister/features/portal/ui/portal_manage_view_model.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart';
import 'package:mister/features/settings/ui/settings_sections.dart';
import 'package:mister/features/students/domain/models/student.dart';
import 'package:mister/l10n/app_localizations.dart';

/// صفحة إدارة روابط البوابة (`/portal-links`) — مرآة
/// `PortalManagePage.tsx` في الويب: مقدمة بسطر واحد + بطاقة
/// إعدادات دخول البوابات (نفس قسم الإعدادات القائم، بحفظ فوري
/// هنا كما الويب) + بحث فوري بعدّاد نتائج + بطاقات الطلاب
/// النشطين بحالة رابط كل طالب وزر «إدارة الرابط».
///
/// زر الإدارة يقود لملف الطالب حيث يعيش شيتا الروابط
/// (PR #376 عند QA) — نقطة الربط عند دمجه: فتح الشيت من هنا
/// مباشرة كما الويب، بلا نسخ كوده.
class PortalManageView extends ConsumerWidget {
  const PortalManageView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(portalManageViewModelProvider);
    final vm = ref.read(portalManageViewModelProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settings_more_portal)),
      body: switch (state.status) {
        UiInitial() || UiLoading() => const LoadingState(),
        UiError(error: final e) => e.kind == AppErrorKind.noTeacher
            ? const Center(child: NoTeacherProfile())
            : Center(
                child: ErrorState(
                  message: localizeAppError(l10n, e),
                  onRetry: vm.load,
                ),
              ),
        UiData(value: final data) => RefreshIndicator(
            onRefresh: vm.load,
            child: _ManageBody(state: state, data: data, vm: vm),
          ),
      },
    );
  }
}

class _ManageBody extends ConsumerWidget {
  const _ManageBody({required this.state, required this.data, required this.vm});

  final PortalManageState state;
  final PortalManageData data;
  final PortalManageViewModel vm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final activeStudents = filterPortalManageStudents(data.students, '');
    final filtered = filterPortalManageStudents(data.students, state.search);
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 24),
      children: [
        AppCard(
          child: Text(
            l10n.portal_manage_intro_short,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        const SizedBox(height: 12),
        AppCard(
          child: SettingsPortalAccessSection(
            access: data.access,
            onChanged: (next) => _saveAndToast(context, ref, next),
          ),
        ),
        if (activeStudents.isNotEmpty) ...[
          const SizedBox(height: 16),
          TextField(
            onChanged: vm.setSearch,
            decoration: InputDecoration(
              hintText: l10n.portal_manage_search_placeholder,
              prefixIcon: const Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.common_results_count(filtered.length),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 12),
        if (activeStudents.isEmpty)
          EmptyState(
            icon: Icons.people_outline,
            title: l10n.portal_manage_empty_title,
            hint: l10n.portal_manage_empty_hint,
          )
        else if (filtered.isEmpty)
          AppCard(
            child: EmptyState(
              icon: Icons.people_outline,
              title: l10n.portal_manage_no_match_title,
              hint: l10n.portal_manage_no_match_hint,
            ),
          )
        else
          for (final student in filtered) ...[
            _StudentLinkCard(
              student: student,
              activeExpiresAt: data.activeExpiryByStudent[student.id],
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }

  /// حفظ فوري + توست النتيجة (نمط الويب: نجاح/خطأ برسالة).
  Future<void> _saveAndToast(
    BuildContext context,
    WidgetRef ref,
    PortalAccessSettings next,
  ) async {
    await vm.saveAccess(next);
    if (!context.mounted) return;
    final l10n = AppLocalizations.of(context);
    final after = ref.read(portalManageViewModelProvider);
    final message = after.messageKey;
    final error = after.errorKey;
    if (message != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.portal_access_saved_toast)),
      );
    } else if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.portal_access_save_error_toast)),
      );
    }
  }
}

/// بطاقة طالب: الاسم + سطر البيانات (كود/صف/ولي أمر) + زر
/// «إدارة الرابط» في الطرف + شارة الحالة على سطرها الخاص
/// (نمط الويب 3A-651 — الشارة لا تلتف أبدًا).
class _StudentLinkCard extends StatelessWidget {
  const _StudentLinkCard({required this.student, required this.activeExpiresAt});

  final Student student;

  /// تاريخ انتهاء الرابط النشط ISO — null يعني «لا يوجد رابط».
  final String? activeExpiresAt;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final guardianPhone = student.guardianPhone;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      student.name,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: '${l10n.portal_manage_code_label} '),
                          TextSpan(
                            text: student.publicCode,
                            style: const TextStyle(
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          if (student.grade != null)
                            TextSpan(
                              text: l10n.portal_manage_grade_part(
                                student.grade!,
                              ),
                            ),
                          if (guardianPhone != null) ...[
                            TextSpan(text: l10n.portal_manage_guardian_part),
                            TextSpan(text: ' $guardianPhone'),
                          ] else
                            TextSpan(text: l10n.portal_manage_no_guardian),
                        ],
                      ),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AppButton(
                label: l10n.portal_manage_link_action,
                icon: Icons.link,
                variant: AppButtonVariant.soft,
                // نقطة الربط: شيتا الروابط في PR #376 — عند دمجه
                // يُفتح شيت ولي الأمر من هنا كما الويب؛ حتى ذلك
                // الحين يقود الزر لملف الطالب حيث مدخلا الشيتين.
                onPressed: () => context.push('/students/${student.id}'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (activeExpiresAt != null)
            AppBadge(
              label: l10n.portal_manage_active_until(
                formatFullDate(
                  l10n,
                  DateTime.parse(activeExpiresAt!.substring(0, 10)),
                ),
              ),
              tone: AppBadgeTone.ok,
            )
          else
            AppBadge(
              label: l10n.portal_manage_no_link,
              tone: AppBadgeTone.neutral,
            ),
        ],
      ),
    );
  }
}
