import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/app_build_info.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_logo.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/list_row.dart';
import 'package:mister/core/widgets/mascot_image.dart';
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

/// الهوية البيضاء (0008): الشعار (رفع/استبدال/حذف — F3-T15
/// §9-12) + الاسم + لون اللهجة + معاينة.
class SettingsBrandSection extends StatelessWidget {
  const SettingsBrandSection({
    required this.nameController,
    required this.accentController,
    required this.accentColor,
    required this.onAccentChanged,
    required this.logoPath,
    required this.logoUrl,
    required this.logoBusy,
    required this.onUploadLogo,
    required this.onRemoveLogo,
    this.accentValue,
    this.onAccentSelected,
    this.carded = false,
    this.footer,
    super.key,
  });

  final TextEditingController nameController;
  final TextEditingController accentController;
  final Color? accentColor;
  final VoidCallback onAccentChanged;

  /// مسار الشعار المحفوظ (`<teacherId>/logo.<ext>`) — null = افتراضي.
  final String? logoPath;

  /// الرابط العام للشعار الحالي (للمعاينة) — null عند غيابه.
  final String? logoUrl;
  final bool logoBusy;
  final VoidCallback onUploadLogo;
  final VoidCallback onRemoveLogo;

  /// اللهجة المختارة كنص hex (null = «بدون لهجة»/الافتراضي) — لو
  /// مُرِّرت، تُرسم شبكة الألوان الجاهزة زي الويب بدل حقل الـhex.
  final String? accentValue;
  final ValueChanged<String?>? onAccentSelected;

  /// يلفّ محتوى القسم في `AppCard` (حشو ١٦) زي كارت الويب — الترويسة
  /// تفضل بره الكارت. مفعّلة في صفحة `/settings/brand` فقط.
  final bool carded;

  /// زر الحفظ — الويب بيحطه جوّه الكارت نفسه، مش برّاه.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final usePalette = onAccentSelected != null;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.settings_brand_intro,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        SettingsBrandLogoArea(
          logoPath: logoPath,
          logoUrl: logoUrl,
          busy: logoBusy,
          onUpload: onUploadLogo,
          onRemove: onRemoveLogo,
        ),
        const SizedBox(height: 16),
        AppTextField(
          label: l10n.settings_brand_name_label,
          controller: nameController,
          hint: l10n.settings_brand_name_placeholder,
        ),
        const SizedBox(height: 16),
        if (usePalette) ...[
          Text(
            l10n.settings_accent_label,
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(fontWeight: FontWeight.w600, color: colors.muted),
          ),
          const SizedBox(height: 8),
        ],
        if (usePalette)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final preset in brandAccentPresets)
                _AccentSwatch(
                  hex: preset.hex,
                  selected: (accentValue ?? '') == preset.hex,
                  onTap: () => onAccentSelected!(preset.hex),
                ),
              _CustomAccentPill(
                controller: accentController,
                onSelected: onAccentSelected!,
                onChanged: onAccentChanged,
              ),
              _AccentDefaultPill(
                selected: accentValue == null,
                onTap: () => onAccentSelected!(null),
              ),
            ],
          )
        else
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
                  color: accentColor ?? colors.soft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.border),
                ),
              ),
            ],
          ),
        if (usePalette) ...[
          const SizedBox(height: 8),
          Text(
            l10n.settings_accent_hint,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: colors.muted),
          ),
        ],
        if (footer != null) ...[
          const SizedBox(height: 16),
          SizedBox(width: double.infinity, child: footer!),
        ],
      ],
    );
    // ترويسة الصفحة الفرعية زي الويب: أيقونة اللوحة + العنوان — بره
    // الكارت في صفحة `/settings/brand` (الويب: الكارت بيبدأ بعد الترويسة).
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.palette_outlined, size: 20, color: colors.primary),
            const SizedBox(width: 6),
            Expanded(child: PageToolBar(title: l10n.settings_section_brand)),
          ],
        ),
        const SizedBox(height: 8),
        if (carded) AppCard(child: body) else body,
      ],
    );
  }
}

/// ألوان اللهجة الجاهزة — نفس قائمة الويب `ACCENT_PRESETS` حرفيًا.
const brandAccentPresets = <({String hex, String labelKey})>[
  (hex: '#4f46e5', labelKey: 'indigo'),
  (hex: '#7c3aed', labelKey: 'violet'),
  (hex: '#1d4ed8', labelKey: 'blue'),
  (hex: '#0f766e', labelKey: 'teal'),
  (hex: '#15803d', labelKey: 'green'),
  (hex: '#b45309', labelKey: 'amber'),
  (hex: '#be185d', labelKey: 'pink'),
  (hex: '#dc2626', labelKey: 'red'),
];

class _AccentSwatch extends StatelessWidget {
  const _AccentSwatch({
    required this.hex,
    required this.selected,
    required this.onTap,
  });

  final String hex;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = parseAccentColor(hex) ?? context.appColors.primary;
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? context.appColors.text : context.appColors.border,
            width: 2,
          ),
        ),
        child: selected
            ? const Icon(Icons.check, size: 20, color: Colors.white)
            : null,
      ),
    );
  }
}

/// «مخصص» — حقل hex داخل حبّة، بنفس مقاس أزرار الويب.
class _CustomAccentPill extends StatelessWidget {
  const _CustomAccentPill({
    required this.controller,
    required this.onSelected,
    required this.onChanged,
  });

  final TextEditingController controller;
  final ValueChanged<String?> onSelected;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final current = parseAccentColor(controller.text) ?? colors.primary;
    return InkWell(
      onTap: () => _pickCustomHex(context),
      borderRadius: BorderRadius.circular(24),
      child: Container(
        height: 48,
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: current,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              l10n.settings_custom,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }

  /// اختيار اللون المخصص — الويب بيفتح color picker أصلي، وهنا dialog
  /// بإدخال hex بنفس القيمة المحفوظة.
  Future<void> _pickCustomHex(BuildContext context) async {
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => _CustomHexDialog(initial: controller.text),
    );
    if (picked == null) return;
    controller.text = picked;
    onChanged();
    onSelected(picked.trim().isEmpty ? null : picked.trim());
  }
}

/// dialog إدخال hex للون المخصص.
class _CustomHexDialog extends StatefulWidget {
  const _CustomHexDialog({required this.initial});

  final String initial;

  @override
  State<_CustomHexDialog> createState() => _CustomHexDialogState();
}

class _CustomHexDialogState extends State<_CustomHexDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.settings_custom),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textAlign: TextAlign.center,
        decoration: const InputDecoration(hintText: '#6c5ce7'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.settings_cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: Text(l10n.settings_save),
        ),
      ],
    );
  }
}

/// «الافتراضي (بدون لهجة)» — حبّة تُرجّع اللهجة لقيمة التطبيق.
class _AccentDefaultPill extends StatelessWidget {
  const _AccentDefaultPill({required this.selected, required this.onTap});

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        height: 48,
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? colors.primary : colors.card,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: selected ? colors.primary : colors.border),
        ),
        child: Text(
          l10n.settings_accent_default,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: selected ? colors.onPrimary : colors.muted,
          ),
        ),
      ),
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
        const SizedBox(height: 8),
        // منتقي متغيّرات القالب (مرآة `AppSettingsSection.tsx`): ضغطة
        // الشريحة بتدرج المفتاح الخام مكان المؤشر — والمحرر بيعرضه شريحة
        // موسومة بالعربي زي الويب.
        AppChipRow(
          children: [
            for (final variable in waTemplateVariables)
              AppChip(
                label: switch (variable) {
                  '{guardian}' => l10n.settings_wa_var_guardian,
                  '{name}' => l10n.settings_wa_var_student,
                  '{period}' => l10n.settings_wa_var_period,
                  '{paid}' => l10n.settings_wa_var_paid,
                  '{total}' => l10n.settings_wa_var_total,
                  _ => l10n.settings_wa_var_balance,
                },
                selected: false,
                onSelected: (_) => insertWaTemplateVariable(
                  templateController,
                  variable,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          l10n.settings_wa_template_vars_hint,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: context.appColors.muted,
            height: 1.6,
          ),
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
        // الويب يرسم مربّع اختيار (Checkbox) لا مفتاحاً — نفس الشكل.
        Row(
          children: [
            Checkbox(
              value: enabled,
              onChanged: (value) => onEnabledChanged(value ?? false),
            ),
            Expanded(
              child: Text(
                l10n.settings_digest_enable_label,
                textAlign: TextAlign.end,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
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
        StudentSection.content => l10n.portal_access_sec_student_content,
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

/// منطقة الشعار داخل قسم الهوية — F3-T15 (§9-12): معاينة الحالية
/// (أو الافتراضي) + رفع/استبدال فوري + حذف بتأكيد خطوتين —
/// مرآة `BrandSection` في الويب حرفيًا.
class SettingsBrandLogoArea extends StatefulWidget {
  const SettingsBrandLogoArea({
    required this.logoPath,
    required this.logoUrl,
    required this.busy,
    required this.onUpload,
    required this.onRemove,
    super.key,
  });

  final String? logoPath;
  final String? logoUrl;
  final bool busy;
  final VoidCallback onUpload;
  final VoidCallback onRemove;

  @override
  State<SettingsBrandLogoArea> createState() => _SettingsBrandLogoAreaState();
}

class _SettingsBrandLogoAreaState extends State<SettingsBrandLogoArea> {
  bool _confirmingRemove = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hasLogo = widget.logoPath != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: widget.logoUrl != null
                  ? Image.network(
                      widget.logoUrl!,
                      width: 56,
                      height: 56,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const AppLogo(size: 56),
                    )
                  : const AppLogo(size: 56),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hasLogo
                        ? l10n.settings_logo_current
                        : l10n.settings_logo_none,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  Text(
                    l10n.settings_logo_hint,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: widget.busy
                    ? l10n.settings_uploading
                    : hasLogo
                        ? l10n.settings_logo_replace
                        : l10n.settings_logo_upload,
                icon: Icons.image_outlined,
                loading: widget.busy,
                onPressed: widget.busy ? null : widget.onUpload,
              ),
            ),
            if (hasLogo) ...[
              const SizedBox(width: 8),
              if (_confirmingRemove) ...[
                AppButton(
                  label: l10n.settings_confirm_delete,
                  variant: AppButtonVariant.danger,
                  onPressed: widget.busy
                      ? null
                      : () {
                          setState(() => _confirmingRemove = false);
                          widget.onRemove();
                        },
                ),
                const SizedBox(width: 8),
                AppButton(
                  label: l10n.settings_undo,
                  variant: AppButtonVariant.ghost,
                  onPressed: () => setState(() => _confirmingRemove = false),
                ),
              ] else
                AppButton(
                  label: l10n.settings_delete,
                  variant: AppButtonVariant.ghost,
                  onPressed: widget.busy
                      ? null
                      : () => setState(() => _confirmingRemove = true),
                ),
            ],
          ],
        ),
      ],
    );
  }
}

/// بطاقة الماسكوت دُفّي — F3-T15 (§9-12 v3.10): مفتاح `show_mascot`
/// (كتابة فورية جزئية) + معرض معاينة قراءة فقط (الأوضاع الاثنا عشر
/// + جُمل §٨) يظهر عند التشغيل فقط — مرآة `MascotSettingsCard`.
/// لا منتقي إكسسوارات: `mascot_accessory` موقوف بلا واجهة في الويب
/// أصلًا (v3.10) — أي اختيار نطاق جديد بقرار مالك.
class SettingsMascotSection extends StatelessWidget {
  const SettingsMascotSection({
    required this.showMascot,
    required this.onChanged,
    super.key,
  });

  final bool showMascot;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ترويسة الصفحة الفرعية زي الويب: أيقونة + «الماسكوت دُفّي».
        Row(
          children: [
            Icon(Icons.pets_outlined, size: 20, color: context.appColors.primary),
            const SizedBox(width: 6),
            Expanded(
              child: PageToolBar(title: l10n.settings_section_mascot),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showMascot) const MascotImage(pose: MascotPose.welcome, size: 56),
            if (showMascot) const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.settings_mascot_title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.settings_mascot_hint,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        // الويب يستخدم مربّع اختيار 24px مع سطرَي العنوان والحالة.
        InkWell(
          onTap: () => onChanged(!showMascot),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.settings_mascot_toggle,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        showMascot
                            ? l10n.settings_mascot_on
                            : l10n.settings_mascot_off,
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: context.appColors.muted),
                      ),
                    ],
                  ),
                ),
                Checkbox(
                  value: showMascot,
                  onChanged: (value) => onChanged(value ?? !showMascot),
                ),
              ],
            ),
          ),
        ),
        if (showMascot) ...[
          const Divider(height: 24),
          Text(
            l10n.settings_mascot_gallery_title,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          Text(
            l10n.settings_mascot_gallery_hint,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          // ارتفاع خلية ثابت صراحة (لا نسبة عرض/ارتفاع): التعليق
          // قد يلتف لسطرين في العروض الضيقة — الارتفاع الثابت
          // يمنع أي فيض تخطيطي في أي عرض.
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              mainAxisExtent: 122,
            ),
            itemCount: MascotPose.values.length,
            itemBuilder: (context, index) {
              final pose = MascotPose.values[index];
              return Container(
                decoration: BoxDecoration(
                  color: context.appColors.soft,
                  borderRadius: BorderRadius.circular(12),
                ),
                padding:
                    const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    MascotImage(pose: pose, size: 48),
                    const SizedBox(height: 6),
                    Text(
                      _poseLabel(l10n, pose),
                      style: Theme.of(context).textTheme.bodySmall,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          for (final line in _galleryLines(l10n))
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${line.label}: ',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextSpan(
                      text: line.text,
                      style: TextStyle(color: context.appColors.muted),
                    ),
                  ],
                ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ],
    );
  }

  String _poseLabel(AppLocalizations l10n, MascotPose pose) => switch (pose) {
        MascotPose.welcome => l10n.settings_mascot_pose_welcome,
        MascotPose.celebrate => l10n.settings_mascot_pose_celebrate,
        MascotPose.attendance => l10n.settings_mascot_pose_attendance,
        MascotPose.empty => l10n.settings_mascot_pose_empty,
        MascotPose.alert => l10n.settings_mascot_pose_alert,
        MascotPose.success => l10n.settings_mascot_pose_success,
        MascotPose.thinking => l10n.settings_mascot_pose_thinking,
        MascotPose.oops => l10n.settings_mascot_pose_oops,
        MascotPose.inspector => l10n.settings_mascot_pose_inspector,
        MascotPose.writing => l10n.settings_mascot_pose_writing,
        MascotPose.explaining => l10n.settings_mascot_pose_explaining,
        MascotPose.star => l10n.settings_mascot_pose_star,
      };

  /// جُمل المعرض الاثنتا عشرة — تُقرأ من مفاتيحها القاموسية
  /// الأصلية أينما وُجدت (مرآة `GALLERY_LINES` في الويب حرفيًا).
  List<({String label, String text})> _galleryLines(AppLocalizations l10n) => [
        (
          label: l10n.settings_mascot_line_label_morning,
          text: l10n.home_welcome_morning,
        ),
        (
          label: l10n.settings_mascot_line_label_evening,
          text: l10n.home_welcome_evening,
        ),
        (
          label: l10n.settings_mascot_line_label_students_empty,
          text: l10n.students_empty_none_title,
        ),
        (
          label: l10n.settings_mascot_line_label_invoices_empty,
          text: l10n.invoices_empty_none_title,
        ),
        (
          label: l10n.settings_mascot_line_label_payment,
          text: l10n.mascot_payment_success,
        ),
        (
          label: l10n.settings_mascot_line_label_attendance,
          text: l10n.mascot_attendance_done,
        ),
        (
          label: l10n.settings_mascot_line_label_at_risk,
          text: l10n.mascot_at_risk,
        ),
        (
          label: l10n.settings_mascot_line_label_search,
          text: l10n.students_empty_no_match_title,
        ),
        (
          label: l10n.settings_mascot_line_label_error,
          text: l10n.mascot_error,
        ),
        (
          label: l10n.settings_mascot_line_label_loading,
          text: l10n.mascot_loading,
        ),
        (
          label: l10n.settings_mascot_line_label_achievement,
          text: l10n.mascot_achievement,
        ),
        (
          label: l10n.settings_mascot_line_label_offline,
          text: l10n.mascot_offline,
        ),
      ];
}

/// قسم خط طباعة المستندات — F3-T15 (§9-12): اختيار من القائمة
/// المغلقة (`printFontKeys`) يُحفظ مع نموذج الإعدادات، وتستهلكه
/// مستندات الفاتورة/الإيصال فعليًا عند الطباعة. مرآة
/// `PrintFontCard` في الويب (بلا حفظ منفصل — شاشة الموبايل
/// حفظها موحّد).
class SettingsPrintFontSection extends StatelessWidget {
  const SettingsPrintFontSection({
    required this.value,
    required this.onChanged,
    super.key,
  });

  /// المفتاح المختار — null = الافتراضي (plex).
  final String? value;
  final ValueChanged<String?> onChanged;

  String _label(AppLocalizations l10n, String key) => switch (key) {
        'cairo' => l10n.settings_print_font_cairo,
        'tajawal' => l10n.settings_print_font_tajawal,
        'almarai' => l10n.settings_print_font_almarai,
        'amiri' => l10n.settings_print_font_amiri,
        _ => l10n.settings_print_font_plex,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final selected = value ?? 'plex';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.print_outlined, size: 20, color: colors.primary),
            const SizedBox(width: 6),
            Expanded(
              child: PageToolBar(title: l10n.settings_section_print_font),
            ),
          ],
        ),
        const SizedBox(height: 8),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.print_outlined, size: 20, color: colors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.settings_print_font_card_title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                l10n.settings_print_font_card_intro,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: colors.muted),
              ),
              const SizedBox(height: 12),
              AppSelectField<String>(
                label: l10n.settings_print_font_card_title,
                value: selected,
                items: [
                  for (final key in printFontKeys)
                    DropdownMenuItem(
                      value: key,
                      child: Text(_label(l10n, key)),
                    ),
                ],
                onChanged: (key) {
                  if (key == null || key == selected) return;
                  onChanged(key == 'plex' ? null : key);
                },
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: colors.soft,
                  border: Border.all(color: colors.border),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  l10n.settings_print_font_preview,
                  style: TextStyle(
                    fontFamily: printFontFamily(selected),
                    fontFamilyFallback: const ['IBM Plex Sans Arabic'],
                    fontSize: 15,
                    height: 1.9,
                  ),
                ),
              ),
            ],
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

/// «إعدادات متقدمة» (طلب مالك 2026-12-04 — مرآة `AdvancedPage`
/// في الويب): قسم هادئ في أسفل الإعدادات جوّاه «منطقة الخطر»
/// وبس اللي فيها مدخل حذف الحساب، فالفعل المدمّر ما يظهرش
/// مكشوف في أي سطح رئيسي. القسم كله لا يُرسم إلا بشروط سلسلة
/// الدخول في الويب (مساحة مالك + بريد غير تجريبي — يحسمها
/// الفيوموديل)؛ وتدفق الحذف وتأكيداته كما هما حرفيًا (حوار
/// التأكيد المزدوج القائم).
class SettingsAdvancedSection extends StatelessWidget {
  const SettingsAdvancedSection({required this.onDeleteAccount, super.key});

  final VoidCallback onDeleteAccount;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageToolBar(title: l10n.settings_advanced_title),
        const SizedBox(height: 16),
        const Divider(),
        const SizedBox(height: 16),
        Text(
          l10n.settings_danger_zone_title,
          style: theme.textTheme.titleMedium
              ?.copyWith(color: colors.badText),
        ),
        const SizedBox(height: 12),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.delete_forever_outlined,
                    size: 22,
                    color: colors.badText,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.settings_delete_account_title,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                l10n.settings_delete_account_body,
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              AppButton(
                label: l10n.settings_delete_account_title,
                variant: AppButtonVariant.danger,
                full: true,
                onPressed: onDeleteAccount,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// «حول التطبيق» (قاعدة المالك 2026-11-25 — مرآة `AboutPage` في
/// الويب): الاسم + سطر ختم الإصدار ووقت النشر الموحّد من بيانات
/// البناء (`AppBuildInfo`) — لا قيمة مكتوبة يدويًا في موضع العرض.
/// السطر محصور في السبلاش وهنا (قرار المالك 2026-12-02).
class SettingsAboutSection extends StatelessWidget {
  const SettingsAboutSection({this.version, this.builtAt, super.key});

  /// قيم البناء — تُمرَّر في اللقطات فقط لتطابق ختم الويب؛ الإنتاج
  /// يقرأها من `--dart-define` كما هي.
  final String? version;
  final String? builtAt;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // الويب يعرض أيقونة المعلومات جنب عنوان الصفحة الفرعية.
        Row(
          children: [
            Icon(Icons.info_outline, size: 20, color: colors.primary),
            const SizedBox(width: 6),
            Expanded(child: PageToolBar(title: l10n.settings_section_about)),
          ],
        ),
        const SizedBox(height: 8),
        // الويب يلفّ السطرين في كارت `SettingsSubPage` — نفس الشكل.
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.shell_app_name,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                AppBuildInfo.versionStamp(
                  l10n,
                  versionOverride: version,
                  builtAtOverride: builtAt,
                ),
                style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// مفاتيح متغيّرات قالب الإيصال بترتيب الويب (`RECEIPT_TEMPLATE_KEYS`).
const waTemplateVariables = <String>[
  '{guardian}',
  '{name}',
  '{period}',
  '{paid}',
  '{total}',
  '{balance}',
];

/// إدراج مفتاح متغيّر مكان المؤشر في محرر القالب (أو في الآخر لو مفيش مؤشر).
void insertWaTemplateVariable(TextEditingController controller, String key) {
  final text = controller.text;
  final selection = controller.selection;
  final start = selection.isValid ? selection.start : text.length;
  final end = selection.isValid ? selection.end : text.length;
  final next = text.replaceRange(start, end, key);
  controller.value = TextEditingValue(
    text: next,
    selection: TextSelection.collapsed(offset: start + key.length),
  );
}
