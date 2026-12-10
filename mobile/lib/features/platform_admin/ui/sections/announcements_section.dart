import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_support_models.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_labels.dart';
import 'package:mister/features/platform_admin/ui/admin_format.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_sections_view_model.dart';
import 'package:mister/features/platform_admin/ui/widgets/admin_panel_section.dart';
import 'package:mister/l10n/app_localizations.dart';

/// قسم إعلانات المنصة — مرآة `AnnouncementsSection` في الويب:
/// نشر (إنشاء فقط — **بلا تعديل إعلان إطلاقًا**) + حذف.
class AdminAnnouncementsSection extends ConsumerWidget {
  const AdminAnnouncementsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final sectionsState = ref.watch(platformAdminSectionsViewModelProvider);
    final state = sectionsState.announcements;
    final vm = ref.read(platformAdminSectionsViewModelProvider.notifier);
    return AdminPanelSection(
      title: l10n.platform_admin_announcements_title,
      state: state.section,
      onRetry: vm.load,
      childBuilder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state.value!.isEmpty)
            Text(
              l10n.platform_admin_announcements_empty,
              style: Theme.of(context).textTheme.bodySmall,
            )
          else
            for (var i = 0; i < state.value!.length; i++) ...[
              if (i > 0) const Divider(height: 20),
              _AnnouncementRow(
                announcement: state.value![i],
                reads: sectionsState.announcementStats?.readsByAnnouncement[
                    state.value![i].id],
                totalTeachers: sectionsState.announcementStats?.totalTeachers,
              ),
            ],
          const SizedBox(height: 18),
          const Divider(),
          const SizedBox(height: 12),
          const _AnnouncementForm(),
        ],
      ),
    );
  }
}

class _AnnouncementRow extends ConsumerWidget {
  const _AnnouncementRow({
    required this.announcement,
    this.reads,
    this.totalTeachers,
  });

  final PlatformAnnouncement announcement;

  /// عدّاد القراءة (0118) — null عند غياب العدّادات فيُخفى السطر.
  final int? reads;
  final int? totalTeachers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final vm = ref.read(platformAdminSectionsViewModelProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                announcement.title,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            AppBadge(
              label: announcementKindLabel(l10n, announcement.kind.wire),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(announcement.body),
        const SizedBox(height: 4),
        Text(
          '${l10n.platform_admin_announcement_published_at}: '
          '${formatAdminDateTime(announcement.publishedAt)}',
          style: theme.textTheme.bodySmall,
        ),
        if (reads != null && totalTeachers != null) ...[
          const SizedBox(height: 2),
          Text(
            l10n.platform_admin_announcement_reads(reads!, totalTeachers!),
            style: theme.textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 6),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppButton(
            label: l10n.platform_admin_announcement_delete,
            variant: AppButtonVariant.ghost,
            onPressed: () => vm.deleteAnnouncement(announcement.id),
          ),
        ),
      ],
    );
  }
}

class _AnnouncementForm extends ConsumerStatefulWidget {
  const _AnnouncementForm();

  @override
  ConsumerState<_AnnouncementForm> createState() => _AnnouncementFormState();
}

class _AnnouncementFormState extends ConsumerState<_AnnouncementForm> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  AnnouncementKind _kind = AnnouncementKind.general;
  DateTime? _scheduledAt;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _pickScheduled() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _scheduledAt ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_scheduledAt ?? now),
    );
    if (!mounted) return;
    setState(() {
      _scheduledAt = DateTime(
        date.year,
        date.month,
        date.day,
        time?.hour ?? 0,
        time?.minute ?? 0,
      );
    });
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    if (_title.text.trim().isEmpty) {
      setState(
        () => _error = l10n.platform_admin_announcement_title_required,
      );
      return;
    }
    if (_body.text.trim().isEmpty) {
      setState(
        () => _error = l10n.platform_admin_announcement_body_required,
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await ref
        .read(platformAdminSectionsViewModelProvider.notifier)
        .publishAnnouncement(
          title: _title.text.trim(),
          body: _body.text.trim(),
          kind: _kind,
          scheduledAt: _scheduledAt?.toUtc().toIso8601String(),
        );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      _title.clear();
      _body.clear();
      setState(() => _scheduledAt = null);
      showAppSuccessToast(
        context,
        l10n.platform_admin_announcement_published_toast,
      );
    } else {
      setState(() => _error = l10n.platform_admin_action_error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          label: l10n.platform_admin_announcement_title_label,
          controller: _title,
          maxLength: 200,
        ),
        const SizedBox(height: 10),
        AppTextArea(
          label: l10n.platform_admin_announcement_body_label,
          controller: _body,
          maxLines: 4,
          maxLength: 4000,
        ),
        const SizedBox(height: 10),
        AppSelectField<AnnouncementKind>(
          label: l10n.platform_admin_announcement_kind_label,
          value: _kind,
          items: [
            for (final kind in announcementKinds)
              DropdownMenuItem(
                value: kind,
                child: Text(announcementKindLabel(l10n, kind.wire)),
              ),
          ],
          onChanged: (value) {
            if (value != null) setState(() => _kind = value);
          },
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: _scheduledAt == null
                    ? l10n.platform_admin_announcement_scheduled_label
                    : formatAdminDateTime(
                        _scheduledAt!.toIso8601String(),
                      ),
                variant: AppButtonVariant.soft,
                icon: Icons.event_outlined,
                onPressed: _pickScheduled,
              ),
            ),
            if (_scheduledAt != null)
              IconButton(
                icon: const Icon(Icons.clear, size: 18),
                tooltip: l10n.platform_admin_cancel,
                onPressed: () => setState(() => _scheduledAt = null),
              ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          FormError(message: _error!),
        ],
        const SizedBox(height: 12),
        AppButton(
          label: l10n.platform_admin_announcement_publish,
          loading: _busy,
          onPressed: _busy ? null : _submit,
        ),
      ],
    );
  }
}
