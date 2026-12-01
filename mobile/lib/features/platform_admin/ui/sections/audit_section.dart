import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_panel_models.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_labels.dart';
import 'package:mister/features/platform_admin/ui/admin_format.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_sections_view_model.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_view_model.dart';
import 'package:mister/features/platform_admin/ui/widgets/admin_panel_section.dart';
import 'package:mister/l10n/app_localizations.dart';

/// سطر الفاعل ← الهدف — الهدف يظهر بس عند وجوده (اسمًا، أو
/// «حساب محذوف» عند وجود معرّفه فقط) — مرآة الويب حرفيًا.
String _actorLine(AppLocalizations l10n, AuditLogRow row) {
  final admin = row.adminLabel ?? l10n.platform_admin_audit_unknown_admin;
  if (row.targetLabel != null) return '$admin ← ${row.targetLabel}';
  if (row.targetTeacherId != null) {
    return '$admin ← ${l10n.platform_admin_audit_unknown_teacher}';
  }
  return admin;
}

/// قسم سجل تدقيق المنصة — مرآة `AuditLogSection` في الويب:
/// مرشّحا حساب/فعل (تغيير أيٍّ منهما يعيد الحدّ لـ٢٠) + صفوف +
/// «عرض المزيد» (الحدّ +٢٠، الإزاحة صفر دائمًا). الفعل المجهول
/// يظهر كما هو بلا اختراع (دالة التسمية النقية).
class AdminAuditSection extends ConsumerWidget {
  const AdminAuditSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final sections = ref.watch(platformAdminSectionsViewModelProvider);
    final vm = ref.read(platformAdminSectionsViewModelProvider.notifier);
    final workspaces =
        ref.watch(platformAdminViewModelProvider).workspaces.value ??
            const [];
    final audit = sections.audit;
    return AdminPanelSection(
      title: l10n.platform_admin_audit_title,
      state: audit.section,
      onRetry: vm.load,
      childBuilder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSelectField<String?>(
            label: l10n.platform_admin_audit_teacher_filter,
            value: sections.auditTeacherId,
            items: [
              DropdownMenuItem(
                value: null,
                child: Text(l10n.platform_admin_audit_all_teachers),
              ),
              for (final workspace in workspaces)
                DropdownMenuItem(
                  value: workspace.teacherId,
                  child: Text(
                    workspace.handle != null
                        ? '@${workspace.handle} — ${workspace.displayName}'
                        : workspace.displayName.isNotEmpty
                            ? workspace.displayName
                            : workspace.ownerEmail,
                  ),
                ),
            ],
            onChanged: (value) => vm.setAuditFilters(
              teacherId: value,
              action: sections.auditAction,
            ),
          ),
          const SizedBox(height: 10),
          AppSelectField<String?>(
            label: l10n.platform_admin_audit_action_filter,
            value: sections.auditAction,
            items: [
              DropdownMenuItem(
                value: null,
                child: Text(l10n.platform_admin_audit_all_actions),
              ),
              for (final action in auditActions)
                DropdownMenuItem(
                  value: action,
                  child: Text(auditActionLabel(l10n, action)),
                ),
            ],
            onChanged: (value) => vm.setAuditFilters(
              teacherId: sections.auditTeacherId,
              action: value,
            ),
          ),
          const SizedBox(height: 12),
          if (audit.value!.rows.isEmpty)
            Text(
              l10n.platform_admin_audit_empty,
              style: theme.textTheme.bodySmall,
            )
          else ...[
            for (var i = 0; i < audit.value!.rows.length; i++) ...[
              if (i > 0) const Divider(height: 18),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          auditActionLabel(
                            l10n,
                            audit.value!.rows[i].action,
                          ),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        formatAdminDateTime(audit.value!.rows[i].createdAt),
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                  Text(
                    _actorLine(l10n, audit.value!.rows[i]),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ],
            if (audit.value!.total > audit.value!.rows.length) ...[
              const SizedBox(height: 12),
              AppButton(
                label: l10n.platform_admin_audit_show_more,
                variant: AppButtonVariant.soft,
                onPressed: vm.auditShowMore,
              ),
            ],
          ],
        ],
      ),
    );
  }
}
