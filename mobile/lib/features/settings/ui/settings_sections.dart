import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/list_row.dart';
import 'package:mister/core/widgets/page_tool_bar.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart';
import 'package:mister/l10n/app_localizations.dart';

/// أقسام شاشة الإعدادات الكاملة (F2-T4 — عقود v2.2 §8-4).
///
/// قيم الحقول حالة الـView (controllers + `setState`)؛ والفيوموديل
/// يملك التحميل والحفظ فقط (نمط `StudentFormViewModel`).
/// النصوص من مفاتيح ARB — مفاتيح الحذف ودخول البوابات من ملحق
/// v2.2؛ وشريحة مدة الرابط `'$days يوم'` بلا مفتاح جمع في الملحق
/// (كما قبل الدلتا).

/// لون اللهجة من نص `#RRGGBB` — غير الصالح = شفاف (بلا كسر).
Color? parseAccentColor(String? raw) {
  if (raw == null || !isValidAccent(raw)) return null;
  final hex = raw.substring(1);
  return Color(int.parse('FF$hex', radix: 16));
}

/// صف مبدّل (Switch) باتجاهي — التسمية start، والمبدّل end.
class SettingsSwitchRow extends StatelessWidget {
  const SettingsSwitchRow({
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    super.key,
  });

  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.bodyLarge),
              if (subtitle != null)
                Text(
                  subtitle!,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
        ),
        Switch(value: value, onChanged: onChanged),
      ],
    );
  }
}

/// الهوية البيضاء (0008): الاسم + لون اللهجة + معاينة.
/// رفع الشعار يبقى ويب (Storage) — المسار الحالي يُحفظ كما هو عند
/// الحفظ ولا يُعرض له محرر هنا (فجوة موثّقة في جسم PR).
class SettingsBrandSection extends StatelessWidget {
  const SettingsBrandSection({
    required this.nameController,
    required this.accentController,
    required this.accentColor,
    required this.onAccentChanged,
    super.key,
  });

  final TextEditingController nameController;
  final TextEditingController accentController;
  final Color? accentColor;
  final VoidCallback onAccentChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageToolBar(title: l10n.settings_section_brand),
        const SizedBox(height: 8),
        Text(
          l10n.settings_brand_intro,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        AppTextField(
          label: l10n.settings_brand_name_label,
          controller: nameController,
          hint: l10n.settings_brand_name_placeholder,
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: AppTextField(
                label: l10n.settings_accent_label,
                controller: accentController,
                hint: '#6c5ce7',
                onChanged: (_) => onAccentChanged(),
              ),
            ),
            const SizedBox(width: 12),
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: accentColor ?? context.appColors.soft,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: context.appColors.border),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// واتساب + نسبة السنتر + التذكير (أعمدة `teacher_settings`).
class SettingsMoneySection extends StatelessWidget {
  const SettingsMoneySection({
    required this.templateController,
    required this.centreShareController,
    required this.reminderMinutes,
    required this.onReminderChanged,
    super.key,
  });

  final TextEditingController templateController;
  final TextEditingController centreShareController;
  final int reminderMinutes;
  final ValueChanged<int> onReminderChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageToolBar(title: l10n.settings_section_whatsapp),
        const SizedBox(height: 8),
        AppTextArea(
          label: l10n.settings_wa_template_label,
          controller: templateController,
          maxLines: 3,
        ),
        const SizedBox(height: 20),
        PageToolBar(title: l10n.settings_section_account),
        const SizedBox(height: 8),
        AppTextField(
          label: l10n.settings_centre_share_label,
          controller: centreShareController,
          keyboardType:
              const TextInputType.numberWithOptions(decimal: true),
        ),
        const SizedBox(height: 12),
        AppField(
          label: l10n.settings_reminder_label,
          child: AppChipRow(
            children: [
              for (final minutes in reminderValues)
                AppChip(
                  label: switch (minutes) {
                    0 => l10n.settings_settings_api_reminder_none,
                    15 => l10n.settings_settings_api_reminder15,
                    30 => l10n.settings_settings_api_reminder30,
                    60 => l10n.settings_settings_api_reminder60,
                    _ => '$minutes',
                  },
                  selected: reminderMinutes == minutes,
                  onSelected: (_) => onReminderChanged(minutes),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// الملخص اليومي Push (0015): تفعيل + وقت + آخر إرسال.
class SettingsDigestSection extends StatelessWidget {
  const SettingsDigestSection({
    required this.enabled,
    required this.onEnabledChanged,
    required this.timeController,
    required this.lastSentOn,
    super.key,
  });

  final bool enabled;
  final ValueChanged<bool> onEnabledChanged;
  final TextEditingController timeController;
  final DateTime? lastSentOn;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageToolBar(title: l10n.settings_digest_title),
        const SizedBox(height: 8),
        Text(
          l10n.settings_digest_intro,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        SettingsSwitchRow(
          title: l10n.settings_digest_enable_label,
          value: enabled,
          onChanged: onEnabledChanged,
        ),
        const SizedBox(height: 12),
        AppTextField(
          label: l10n.settings_digest_time_label,
          controller: timeController,
          hint: '07:30',
          keyboardType: TextInputType.datetime,
          enabled: enabled,
        ),
        if (lastSentOn != null) ...[
          const SizedBox(height: 8),
          Text(
            l10n.settings_digest_last_sent(
              '${lastSentOn!.year}-${lastSentOn!.month.toString().padLeft(2, '0')}-${lastSentOn!.day.toString().padLeft(2, '0')}',
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}

/// إعدادات دخول البوابات (0037): مدة الرابط + أقسام ولي الأمر
/// والطالب الظاهرة. النصوص من مفاتيح ARB (ملحق v2.2).
class SettingsPortalAccessSection extends StatelessWidget {
  const SettingsPortalAccessSection({
    required this.access,
    required this.onChanged,
    super.key,
  });

  final PortalAccessSettings access;
  final ValueChanged<PortalAccessSettings> onChanged;

  String _guardianLabel(AppLocalizations l10n, GuardianSection section) =>
      switch (section) {
        GuardianSection.attendance =>
          l10n.portal_access_sec_guardian_attendance,
        GuardianSection.scores => l10n.portal_access_sec_guardian_scores,
        GuardianSection.notes => l10n.portal_access_sec_guardian_notes,
        GuardianSection.money => l10n.portal_access_sec_guardian_money,
        GuardianSection.groups => l10n.portal_access_sec_guardian_groups,
      };

  String _studentLabel(AppLocalizations l10n, StudentSection section) =>
      switch (section) {
        StudentSection.schedule => l10n.portal_access_sec_student_schedule,
        StudentSection.homework => l10n.portal_access_sec_student_homework,
        StudentSection.grades => l10n.portal_access_sec_student_grades,
        StudentSection.money => l10n.portal_access_sec_student_money,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageToolBar(title: l10n.portal_access_settings_title),
        const SizedBox(height: 8),
        AppField(
          label: l10n.portal_access_default_ttl_label,
          child: AppChipRow(
            children: [
              for (final days in ttlPresetDays)
                AppChip(
                  label: '$days يوم',
                  selected: access.ttlDays == days,
                  onSelected: (_) => onChanged(
                    access.copyWith(ttlDays: days),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(l10n.portal_access_guardian_sections_title),
        const SizedBox(height: 4),
        for (final section in GuardianSection.values)
          SettingsSwitchRow(
            title: _guardianLabel(l10n, section),
            value: access.guardian[section] ?? true,
            onChanged: (value) => onChanged(
              access.copyWith(
                guardian: {...access.guardian, section: value},
              ),
            ),
          ),
        const SizedBox(height: 16),
        Text(l10n.portal_access_student_sections_title),
        const SizedBox(height: 4),
        for (final section in StudentSection.values)
          SettingsSwitchRow(
            title: _studentLabel(l10n, section),
            value: access.student[section] ?? true,
            onChanged: (value) => onChanged(
              access.copyWith(
                student: {...access.student, section: value},
              ),
            ),
          ),
      ],
    );
  }
}

/// الباقة والاستحقاق — بلا عقد في §8-4 (لا `PlanRepository`)،
/// فالسطح حالة «قريبًا» مصممة حتى ينشر الخط أ عقدها؛ لا رقم مخترع
/// ولا باقة مفترضة.
/// صف دخول شاشة الباقة — F3-T12 (§9-10): البطاقة القديمة
/// «الباقة والاستحقاق» (نص خام + شارة «قريبًا») استُبدلت بصف
/// دخول لشاشة الباقة الحقيقية (مرآة `SubscriptionCard`).
class SettingsPlanSection extends StatelessWidget {
  const SettingsPlanSection({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppListRow(
      leading: const Icon(Icons.workspace_premium_outlined),
      title: l10n.settings_section_plan,
      trailing: const Icon(Icons.arrow_forward_ios, size: 16),
      onTap: () => context.push('/settings/plan'),
    );
  }
}
