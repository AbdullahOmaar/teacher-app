import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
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

/// مفاتيح متغيرات قالب الإيصال — `RECEIPT_TEMPLATE_KEYS` في
/// `invoices/apiReceipt.ts` حرفيًا (النص المخزَّن بالمفاتيح الخام).
const List<String> receiptTemplateKeys = [
  '{guardian}',
  '{name}',
  '{period}',
  '{paid}',
  '{total}',
  '{balance}',
];

/// تسميات المتغيرات العربية/الإنجليزية من ARB — مرآة
/// `LABEL_BY_KEY` في `TemplateTextEditor.tsx`.
Map<String, String> receiptTemplateLabels(AppLocalizations l10n) => {
      '{guardian}': l10n.settings_wa_var_guardian,
      '{name}': l10n.settings_wa_var_student,
      '{period}': l10n.settings_wa_var_period,
      '{paid}': l10n.settings_wa_var_paid,
      '{total}': l10n.settings_wa_var_total,
      '{balance}': l10n.settings_wa_var_balance,
    };

/// متحكم محرر قالب الإيصال — مرآة `TemplateTextEditor` في الويب:
/// المتغيرات تظهر شرائح موسومة بتسميتها العربية فقط (المفتاح
/// الخام لا يظهر أبدًا)، والنص المخزَّن يبقى بالمفاتيح الخام
/// حرفيًا فلا يتغيّر خط التعويض والحفظ.
class TemplateTextController extends TextEditingController {
  TemplateTextController({super.text});

  /// تسميات المتغيرات بلغة الواجهة الحالية — تُضبط من الـView
  /// عند كل بناء (تتبع تبديل اللغة).
  Map<String, String> labels = const {};

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final colors = context.appColors;
    final children = <InlineSpan>[];
    var rest = text;
    while (rest.isNotEmpty) {
      String? hitKey;
      var hitIndex = rest.length;
      for (final key in receiptTemplateKeys) {
        final i = rest.indexOf(key);
        if (i >= 0 && i < hitIndex) {
          hitIndex = i;
          hitKey = key;
        }
      }
      if (hitKey == null) {
        children.add(TextSpan(text: rest, style: style));
        break;
      }
      if (hitIndex > 0) {
        children.add(TextSpan(text: rest.substring(0, hitIndex), style: style));
      }
      children.add(
        TextSpan(
          text: ' ${labels[hitKey] ?? hitKey} ',
          style: (style ?? const TextStyle()).copyWith(
            backgroundColor: colors.soft,
            color: colors.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
      rest = rest.substring(hitIndex + hitKey.length);
    }
    return TextSpan(style: style, children: children);
  }

  /// إدراج متغير عند المؤشر (أو في الآخر) — مرآة
  /// `insertVariable` في الويب.
  void insertVariable(String key) {
    final sel = selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final next = text.replaceRange(start, end, key);
    value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + key.length),
    );
  }
}

/// حذف ذرّي لمتغير القالب: أي حذف يمسّ جزءًا من مفتاح معروف
/// يحذف المفتاح كله دفعة واحدة (مرآة شريحة الويب غير القابلة
/// للتحرير من جواها). دالة نقية مختبرة وحدويًا.
String applyTemplateDeletion(String oldText, String newText) {
  if (newText.length >= oldText.length) return newText;
  // موضع أول اختلاف وآخره لاستنتاج مدى الحذف في النص القديم.
  var start = 0;
  while (start < newText.length && oldText[start] == newText[start]) {
    start++;
  }
  var oldEnd = oldText.length;
  var newEnd = newText.length;
  while (oldEnd > start &&
      newEnd > start &&
      oldText[oldEnd - 1] == newText[newEnd - 1]) {
    oldEnd--;
    newEnd--;
  }
  var deleteStart = start;
  var deleteEnd = oldEnd;
  for (final key in receiptTemplateKeys) {
    var from = 0;
    while (true) {
      final i = oldText.indexOf(key, from);
      if (i < 0) break;
      final keyEnd = i + key.length;
      if (i < deleteEnd && keyEnd > deleteStart) {
        if (i < deleteStart) deleteStart = i;
        if (keyEnd > deleteEnd) deleteEnd = keyEnd;
      }
      from = i + 1;
    }
  }
  if (deleteStart == start && deleteEnd == oldEnd) return newText;
  return oldText.replaceRange(deleteStart, deleteEnd, '');
}

/// منسّق إدخال يفرض الحذف الذرّي لمتغيرات القالب.
class TemplateDeletionFormatter extends TextInputFormatter {
  const TemplateDeletionFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final next = applyTemplateDeletion(oldValue.text, newValue.text);
    if (next == newValue.text) return newValue;
    final offset = newValue.selection.baseOffset.clamp(0, next.length);
    return TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: offset),
    );
  }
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
    required this.onAccentPicked,
    required this.logoPath,
    required this.logoUrl,
    required this.logoBusy,
    required this.onUploadLogo,
    required this.onRemoveLogo,
    super.key,
  });

  final TextEditingController nameController;
  final TextEditingController accentController;
  final Color? accentColor;
  final VoidCallback onAccentChanged;

  /// اختيار لهجة من العيّنات/الافتراضي (null = الافتراضي بلا
  /// لهجة) — مرآة `setBrandAccent` في الويب.
  final ValueChanged<String?> onAccentPicked;

  /// مسار الشعار المحفوظ (`<teacherId>/logo.<ext>`) — null = افتراضي.
  final String? logoPath;

  /// الرابط العام للشعار الحالي (للمعاينة) — null عند غيابه.
  final String? logoUrl;
  final bool logoBusy;
  final VoidCallback onUploadLogo;
  final VoidCallback onRemoveLogo;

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
          maxLength: 80,
        ),
        const SizedBox(height: 12),
        AppField(
          label: l10n.settings_accent_label,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // عيّنات اللهجة + مخصص + افتراضي — مرآة BrandSection
              // في الويب (دوائر 48 بعلامة عند النشاط).
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final hex in accentPresets)
                    _AccentSwatch(
                      hex: hex,
                      label: _accentLabel(l10n, hex),
                      active: accentController.text.trim().toLowerCase() ==
                          hex,
                      onTap: () => onAccentPicked(hex),
                    ),
                  AppChip(
                    label: l10n.settings_accent_default,
                    selected: accentController.text.trim().isEmpty,
                    onSelected: (_) => onAccentPicked(null),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: AppTextField(
                      label: l10n.settings_custom_color_title,
                      controller: accentController,
                      hint: '#4f46e5',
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
              const SizedBox(height: 8),
              Text(
                l10n.settings_accent_hint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

String _accentLabel(AppLocalizations l10n, String hex) => switch (hex) {
      '#7c3aed' => l10n.common_accent_violet,
      '#1d4ed8' => l10n.common_accent_blue,
      '#0f766e' => l10n.common_accent_teal,
      '#15803d' => l10n.common_accent_green,
      '#b45309' => l10n.common_accent_amber,
      '#be185d' => l10n.common_accent_pink,
      '#dc2626' => l10n.common_accent_red,
      _ => l10n.common_accent_indigo,
    };

/// دائرة عيّنة لهجة 48 — مرآة أزرار `ACCENT_PRESETS` في الويب.
class _AccentSwatch extends StatelessWidget {
  const _AccentSwatch({
    required this.hex,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String hex;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      selected: active,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: parseAccentColor(hex),
            shape: BoxShape.circle,
            border: Border.all(
              color: active
                  ? Theme.of(context).colorScheme.onSurface
                  : context.appColors.border,
              width: 2,
            ),
          ),
          child: active
              ? const Icon(Icons.check, size: 20, color: Colors.white)
              : null,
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

  final TemplateTextController templateController;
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
        AppField(
          label: l10n.settings_wa_template_label,
          child: TextField(
            controller: templateController,
            maxLines: 3,
            inputFormatters: const [TemplateDeletionFormatter()],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          l10n.settings_wa_template_vars_hint,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        // شرائح منتقي المتغيرات — ضغطة تُدرج عند المؤشر (مرآة
        // AppSettingsSection في الويب).
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final entry in receiptTemplateLabels(l10n).entries)
              AppChip(
                label: entry.value,
                selected: false,
                onSelected: (_) => templateController.insertVariable(entry.key),
              ),
          ],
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
        SettingsSwitchRow(
          title: l10n.settings_mascot_toggle,
          subtitle: showMascot
              ? l10n.settings_mascot_on
              : l10n.settings_mascot_off,
          value: showMascot,
          onChanged: onChanged,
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
    final selected = value ?? 'plex';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageToolBar(title: l10n.settings_section_print_font),
        const SizedBox(height: 8),
        Text(
          l10n.settings_print_font_card_intro,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        AppChipRow(
          children: [
            for (final key in printFontKeys)
              AppChip(
                label: _label(l10n, key),
                selected: selected == key,
                onSelected: (_) => onChanged(key == 'plex' ? null : key),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: context.appColors.soft,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            l10n.settings_print_font_preview,
            style: TextStyle(
              fontFamily: printFontFamily(selected),
              fontFamilyFallback: const ['IBM Plex Sans Arabic'],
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
