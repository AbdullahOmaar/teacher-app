import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/app_build_info.dart';
import 'package:mister/core/config/app_flavor.dart';
import 'package:mister/core/data/supabase_service.dart' show AppConfig;
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/appearance_providers.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_logo.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/core/widgets/list_row.dart';
import 'package:mister/core/widgets/page_tool_bar.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/feedback/ui/feedback_view_model.dart';
import 'package:mister/features/new_features/ui/new_badge_view.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_view_model.dart';
import 'package:mister/features/new_features/ui/new_features_view_model.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart';
import 'package:mister/features/settings/ui/delete_account_dialog.dart';
import 'package:mister/features/settings/ui/settings_cards.dart';
import 'package:mister/features/settings/ui/settings_sections.dart';
import 'package:mister/features/settings/ui/settings_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// ظهور أسطح التطوير/الديمو (مبدّل اللغة + معرض المكونات) —
/// مرآة `LANGUAGE_SWITCH_VISIBLE` في الويب (قرار مالك
/// 2026-12-01): ظاهر في التطوير والديمو فقط ومخفي من بناء
/// الإنتاج تمامًا. بناء الديمو يضبط
/// `--dart-define=SHOW_LANGUAGE_SWITCH=true`.
bool get showDevSurfaces => !kReleaseMode ||
    AppConfig.flavor == AppFlavor.dev ||
    const bool.fromEnvironment('SHOW_LANGUAGE_SWITCH');

/// الإعدادات — القشرة + الإعدادات الكاملة (F2-T4 — عقود v2.2 §8-4).
///
/// الأقسام: المظهر/اللغة (محليان — فيز 1) + الهوية البيضاء + واتساب/
/// نسبة السنتر/التذكير + الملخص اليومي + دخول البوابات + الباقة
/// («قريبًا») + حذف الحساب (حوار تأكيد مزدوج) + مداخل خدمات
/// المعلّم (F2-T3) ومعرض المكونات (F1-T3).
/// سطر الإصدار من بيانات البناء (قاعدة مالك 2026-11-25).
/// قيم حقول النموذج حالة View (controllers)؛ والفيوموديل يملك
/// التحميل والحفظ فقط.
class SettingsView extends ConsumerStatefulWidget {
  const SettingsView({super.key});

  @override
  ConsumerState<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends ConsumerState<SettingsView> {
  late final TextEditingController _brandName;
  late final TextEditingController _accent;
  late final TemplateTextController _template;
  late final TextEditingController _centreShare;
  late final TextEditingController _digestTime;

  int _reminderMinutes = 0;
  bool _digestEnabled = false;
  PortalAccessSettings? _portalAccess;
  Color? _accentColor;

  /// خط الطباعة المختار (F3-T15) — قيمة نموذج تُحفظ مع الحفظ
  /// الموحّد، وتستهلكها مستندات الطباعة فعليًا.
  String? _printFont;

  /// ظهور الماسكوت (F3-T15) — حالة متفائلة محلية؛ الكتابة فورية
  /// جزئية عبر الفيوموديل، والفشل يعيدها للقيمة المحفوظة.
  bool _showMascot = true;

  /// آخر `updatedAt` عُبّئت منه الحقول — يُعبَّأ من جديد بعد كل حفظ.
  DateTime? _populatedAt;

  TeacherSettings? _loaded;

  @override
  void initState() {
    super.initState();
    _brandName = TextEditingController();
    _accent = TextEditingController();
    _template = TemplateTextController();
    _centreShare = TextEditingController();
    _digestTime = TextEditingController();
  }

  @override
  void dispose() {
    _brandName.dispose();
    _accent.dispose();
    _template.dispose();
    _centreShare.dispose();
    _digestTime.dispose();
    super.dispose();
  }

  void _populate(TeacherSettings settings) {
    _loaded = settings;
    _brandName.text = settings.brandName ?? '';
    _accent.text = settings.brandAccent ?? '';
    _template.text = settings.whatsappTemplate;
    _centreShare.text = _formatShare(settings.centerSharePercent);
    _digestTime.text = settings.pushDailyDigestTime;
    _reminderMinutes = settings.reminderMinutes;
    _digestEnabled = settings.pushDailyDigestEnabled;
    _portalAccess = PortalAccessSettings.fromSettings(settings);
    _accentColor = parseAccentColor(settings.brandAccent);
    _printFont = settings.printFont;
    _showMascot = settings.showMascot;
  }

  static String _formatShare(double value) {
    final text = value.toStringAsFixed(2);
    return text.endsWith('.00')
        ? value.toInt().toString()
        : text.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
  }

  SettingsTheme _currentTheme() {
    final mode = ref.read(themeModeProvider);
    return switch (mode) {
      ThemeMode.light => SettingsTheme.light,
      ThemeMode.dark => SettingsTheme.dark,
      _ => SettingsTheme.auto,
    };
  }

  Future<void> _save() async {
    final loaded = _loaded;
    final access = _portalAccess;
    if (loaded == null || access == null) return;
    final share = double.tryParse(_centreShare.text.trim());
    // حفظ شامل (v2.2): الإعدادات عبر `update` + دخول البوابات عبر
    // `updatePortalAccess` المنفصلة — في دورة واحدة.
    await ref.read(settingsViewModelProvider.notifier).saveAll(
          TeacherSettingsInput(
            whatsappTemplate: _template.text,
            centerSharePercent: share ?? double.nan,
            reminderMinutes: _reminderMinutes,
            theme: _currentTheme(),
            brandName: _brandName.text,
            brandLogoPath: loaded.brandLogoPath,
            brandAccent: _accent.text,
            pushDailyDigestEnabled: _digestEnabled,
            pushDailyDigestTime: _digestTime.text.trim(),
            printFont: _printFont,
          ),
          access,
        );
  }

  /// تبديل الماسكوت: تفاؤلي في الواجهة + كتابة فورية عبر الفيوموديل.
  void _toggleMascot(bool visible) {
    setState(() => _showMascot = visible);
    ref.read(settingsViewModelProvider.notifier).setMascotVisible(visible);
  }

  /// نص توست إشعار الشعار/الماسكوت — مفاتيح النجاح تُقرأ مباشرة،
  /// والأخطاء عبر مترجم الأخطاء (لا نص خام أبدًا).
  String _noticeText(AppLocalizations l10n, SettingsFormState state) {
    final key = state.noticeKey!;
    if (!state.noticeError) {
      return switch (key) {
        'settings_logo_uploaded' => l10n.settings_logo_uploaded,
        'settings_logo_removed' => l10n.settings_logo_removed,
        _ => l10n.settings_settings_saved,
      };
    }
    if (key == 'settings_mascot_save_failed') {
      // عند فشل حفظ الماسكوت: إعادة المفتاح للقيمة المحفوظة.
      final loaded = _loaded;
      if (loaded != null && _showMascot != loaded.showMascot) {
        setState(() => _showMascot = loaded.showMascot);
      }
      return l10n.settings_mascot_save_failed;
    }
    return localizeAppError(
      l10n,
      AppError(kind: AppErrorKind.validation, arbKey: key),
    );
  }

  void _showDeleteDialog() {
    showDialog<void>(
      context: context,
      builder: (context) => DeleteAccountDialog(
        onOpenBackup: _openBackupFromDeleteDialog,
      ),
    );
  }

  /// من تلميح النسخة في حوار الحذف: إغلاق الحوار ثم فتح `/backup`
  /// (الدفع في microtask حتى يكتمل إغلاق الحوار أولًا).
  void _openBackupFromDeleteDialog() {
    Navigator.of(context).pop();
    Future.microtask(() {
      if (mounted) context.push('/backup');
    });
  }

  Widget _content(
    SettingsFormState formState,
    ThemeMode themeMode,
    Locale locale, {
    required TeacherSettings? settings,
  }) {
    _template.labels =
        receiptTemplateLabels(AppLocalizations.of(context));
    return _SettingsContent(
      formState: formState,
      settings: settings,
      themeMode: themeMode,
      locale: locale,
      brandNameController: _brandName,
      accentController: _accent,
      templateController: _template,
      centreShareController: _centreShare,
      digestTimeController: _digestTime,
      reminderMinutes: _reminderMinutes,
      onReminderChanged: (value) =>
          setState(() => _reminderMinutes = value),
      digestEnabled: _digestEnabled,
      onDigestEnabledChanged: (value) =>
          setState(() => _digestEnabled = value),
      portalAccess: _portalAccess,
      onPortalAccessChanged: (value) =>
          setState(() => _portalAccess = value),
      accentColor: _accentColor,
      onAccentChanged: () => setState(
        () => _accentColor = parseAccentColor(_accent.text.trim()),
      ),
      onAccentPicked: (hex) => setState(() {
        _accent.text = hex ?? '';
        _accentColor = parseAccentColor(hex);
      }),
      printFont: _printFont,
      onPrintFontChanged: (value) {
        setState(() => _printFont = value);
        ref.read(settingsViewModelProvider.notifier).setPrintFont(value);
      },
      showMascot: _showMascot,
      onMascotChanged: _toggleMascot,
      onSave: _save,
      onDeleteAccount: _showDeleteDialog,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final themeMode = ref.watch(themeModeProvider);
    final locale = ref.watch(localeProvider);
    final formState = ref.watch(settingsViewModelProvider);

    ref.listen(settingsViewModelProvider, (prev, next) {
      final settingsState = next.settings;
      if (settingsState is UiData<TeacherSettings>) {
        final settings = settingsState.value;
        // التعبئة فور وصول البيانات (خارج البناء — التحميل غير
        // متزامن دائمًا) حتى لا يظهر المحتوى إطارًا بلا قسم
        // البوابات قبل تعبئة الحقول.
        if (_populatedAt != settings.updatedAt) {
          _populatedAt = settings.updatedAt;
          setState(() => _populate(settings));
        }
      }
      if (next.saved && !(prev?.saved ?? false)) {
        showAppToast(context, l10n.settings_settings_saved);
      }
      if (next.noticeKey != null && next.noticeKey != prev?.noticeKey) {
        showAppToast(context, _noticeText(l10n, next));
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.shell_title_settings),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: l10n.shell_back,
          onPressed: () => context.pop(),
        ),
      ),
      body: (formState.access != null &&
              !formState.access!.hasManagedCentre)
          ? _content(formState, themeMode, locale, settings: null)
          : switch (formState.settings) {
        UiLoading<TeacherSettings>() ||
        UiInitial<TeacherSettings>() =>
          const LoadingState(),
        UiError<TeacherSettings>(:final error) => Center(
            child: ErrorState(
              message: localizeAppError(l10n, error),
              onRetry: () =>
                  ref.read(settingsViewModelProvider.notifier).load(),
            ),
          ),
        UiData<TeacherSettings>(:final value) =>
          _content(formState, themeMode, locale, settings: value),
      },
    );
  }
}

class _SettingsContent extends ConsumerWidget {
  const _SettingsContent({
    required this.formState,
    required this.settings,
    required this.themeMode,
    required this.locale,
    required this.brandNameController,
    required this.accentController,
    required this.templateController,
    required this.centreShareController,
    required this.digestTimeController,
    required this.reminderMinutes,
    required this.onReminderChanged,
    required this.digestEnabled,
    required this.onDigestEnabledChanged,
    required this.portalAccess,
    required this.onPortalAccessChanged,
    required this.accentColor,
    required this.onAccentChanged,
    required this.onAccentPicked,
    required this.printFont,
    required this.onPrintFontChanged,
    required this.showMascot,
    required this.onMascotChanged,
    required this.onSave,
    required this.onDeleteAccount,
  });

  final SettingsFormState formState;

  /// null = بلا سنتر مُدار (مساعد فقط) — لا نموذج إعدادات.
  final TeacherSettings? settings;
  final ThemeMode themeMode;
  final Locale locale;
  final TextEditingController brandNameController;
  final TextEditingController accentController;
  final TemplateTextController templateController;
  final TextEditingController centreShareController;
  final TextEditingController digestTimeController;
  final int reminderMinutes;
  final ValueChanged<int> onReminderChanged;
  final bool digestEnabled;
  final ValueChanged<bool> onDigestEnabledChanged;
  final PortalAccessSettings? portalAccess;
  final ValueChanged<PortalAccessSettings> onPortalAccessChanged;
  final Color? accentColor;
  final VoidCallback onAccentChanged;
  final ValueChanged<String?> onAccentPicked;
  final String? printFont;
  final ValueChanged<String?> onPrintFontChanged;
  final bool showMascot;
  final ValueChanged<bool> onMascotChanged;
  final VoidCallback onSave;
  final VoidCallback onDeleteAccount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final access0 = formState.access;
    final hasManaged = access0?.hasManagedCentre ?? true;
    final isOwner = access0?.isOwnerWorkspace ?? true;
    // F3-T9 — شارة غير المقروء على صف الملاحظات (مرآة شارة
    // `SideNav.tsx` في الويب): المراقبة هنا تحمّل القائمة +
    // العدّاد مرة واحدة عند فتح الإعدادات.
    final feedbackState = ref.watch(feedbackViewModelProvider);
    final access = portalAccess;
    // F3-T8 — شارات «جديد» على مداخل الخصائص غير المشاهَدة
    // (مرآة `NewBadge` في قائمة «المزيد» بالويب)؛ null = حالة
    // «شوهدت» غير معروفة بعد ⇒ بلا شارات (رهن الويب).
    final seenIds = ref.watch(newFeaturesViewModelProvider);
    bool unseen(String id) => seenIds != null && !seenIds.contains(id);
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 24),
      children: [
        const Center(child: AppLogo(size: 56, showTitle: true)),
        const SizedBox(height: 8),
        Center(
          child: Text(
            AppBuildInfo.releaseLine,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        const SizedBox(height: 24),
        // بطاقة تأكيد البريد ذاتية الإخفاء (مرآة فهرس الويب).
        const SettingsEmailConfirmCard(),
        PageToolBar(title: l10n.settings_theme_label),
        const SizedBox(height: 8),
        AppChipRow(
          children: [
            AppChip(
              label: l10n.settings_settings_api_theme_auto,
              selected: themeMode == ThemeMode.system,
              onSelected: (_) {
                ref.read(themeModeProvider.notifier).state = ThemeMode.system;
                ref
                    .read(settingsViewModelProvider.notifier)
                    .setTheme(SettingsTheme.auto);
              },
            ),
            AppChip(
              label: l10n.settings_settings_api_theme_light,
              selected: themeMode == ThemeMode.light,
              onSelected: (_) {
                ref.read(themeModeProvider.notifier).state = ThemeMode.light;
                ref
                    .read(settingsViewModelProvider.notifier)
                    .setTheme(SettingsTheme.light);
              },
            ),
            AppChip(
              label: l10n.settings_settings_api_theme_dark,
              selected: themeMode == ThemeMode.dark,
              onSelected: (_) {
                ref.read(themeModeProvider.notifier).state = ThemeMode.dark;
                ref
                    .read(settingsViewModelProvider.notifier)
                    .setTheme(SettingsTheme.dark);
              },
            ),
          ],
        ),
        // مبدّل اللغة مخفي من الإنتاج (قرار مالك 2026-12-01 —
        // مرآة LANGUAGE_SWITCH_VISIBLE في الويب).
        if (showDevSurfaces) ...[
        const SizedBox(height: 20),
        // أسماء اللغات أعلام (لا تُترجم) — العنوان نفسه بمفتاح ARB (عقود v1.2).
        PageToolBar(
          title: l10n.settings_language_title,
        ),
        const SizedBox(height: 8),
        AppChipRow(
          children: [
            AppChip(
              label: 'العربية',
              selected: locale.languageCode == 'ar',
              onSelected: (_) =>
                  ref.read(localeProvider.notifier).state = const Locale('ar'),
            ),
            AppChip(
              label: 'English',
              selected: locale.languageCode == 'en',
              onSelected: (_) =>
                  ref.read(localeProvider.notifier).state = const Locale('en'),
            ),
          ],
        ),
        ],
        if (hasManaged) ...[
        const SizedBox(height: 20),
        const Divider(),
        SettingsBrandSection(
          nameController: brandNameController,
          accentController: accentController,
          accentColor: accentColor,
          onAccentChanged: onAccentChanged,
          onAccentPicked: onAccentPicked,
          logoPath: settings?.brandLogoPath,
          logoUrl: brandLogoPublicUrl(
            AppConfig.supabaseUrl,
            settings?.brandLogoPath,
          ),
          logoBusy: formState.logoBusy,
          onUploadLogo: () =>
              ref.read(settingsViewModelProvider.notifier).uploadLogo(),
          onRemoveLogo: () =>
              ref.read(settingsViewModelProvider.notifier).removeLogo(),
        ),
        // خط الطباعة سطح مالك فقط (مرآة PrintFontCard في الويب).
        if (isOwner) ...[
          const SizedBox(height: 20),
          const Divider(),
          SettingsPrintFontSection(
            value: printFont,
            onChanged: onPrintFontChanged,
          ),
        ],
        const SizedBox(height: 20),
        const Divider(),
        SettingsMoneySection(
          templateController: templateController,
          centreShareController: centreShareController,
          reminderMinutes: reminderMinutes,
          onReminderChanged: onReminderChanged,
        ),
        // الملخص اليومي سطح مالك فقط (داخل بطاقة Push في الويب).
        if (isOwner) ...[
          const SizedBox(height: 20),
          const Divider(),
          SettingsDigestSection(
            enabled: digestEnabled,
            onEnabledChanged: onDigestEnabledChanged,
            timeController: digestTimeController,
            lastSentOn: settings?.pushDailyDigestLastSentOn,
          ),
        ],
        // الماسكوت سطح مالك فقط (مرآة MascotCard في الويب).
        if (isOwner) ...[
          const SizedBox(height: 20),
          const Divider(),
          SettingsMascotSection(
            showMascot: showMascot,
            onChanged: onMascotChanged,
          ),
        ],
        const SizedBox(height: 20),
        const Divider(),
        if (access != null)
          SettingsPortalAccessSection(
            access: access,
            onChanged: onPortalAccessChanged,
          ),
        // الباقة وحذف الحساب سطحا مالك فقط (مرآة فهرس الويب:
        // صفّا الباقة والفريق بشرط ownTeacher && isOwnerWorkspace،
        // وصفحة الحذف OwnerOnly).
        if (isOwner) ...[
          const SizedBox(height: 20),
          const Divider(),
          const SettingsPlanSection(),
        ],
        const SizedBox(height: 20),
        const Divider(),
        SettingsAccountIdCard(handle: access0?.ownHandle),
        if (isOwner) ...[
        const SizedBox(height: 20),
        PageToolBar(title: l10n.settings_section_account),
        const SizedBox(height: 8),
        AppCard(
          child: Row(
            children: [
              const Icon(Icons.delete_forever_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: Text(l10n.settings_delete_account_title),
              ),
              AppButton(
                label: l10n.settings_delete,
                variant: AppButtonVariant.danger,
                onPressed: onDeleteAccount,
              ),
            ],
          ),
        ),
        ],
        const SizedBox(height: 20),
        if (formState.saveError != null) ...[
          FormError(
            message: localizeAppError(
              l10n,
              AppError(
                kind: AppErrorKind.validation,
                arbKey: formState.saveError!,
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        AppButton(
          label: l10n.settings_save_settings,
          full: true,
          loading: formState.saving,
          onPressed: formState.saving ? null : onSave,
        ),
        ],
        const SizedBox(height: 20),
        const Divider(),
        // صف معرض المكونات سطح تطوير — مخفي من الإنتاج.
        if (showDevSurfaces)
        AppListRow(
          leading: const Icon(Icons.widgets_outlined),
          // سطح تطوير — عنوانه من مواصفة F1-T3 لا من القاموس.
          title: 'معرض المكونات',
          subtitle: 'F1-T3 — Component Gallery',
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: () => context.push('/gallery'),
        ),
        const Divider(),
        // F2-T3 — خدمات المعلم: تحليلات/إشعارات/مساعد/ملاحظات.
        // الدخول من الإعدادات (النمط القائم)؛ والقشرة 4 تبويبات.
        AppListRow(
          leading: const Icon(Icons.bar_chart_outlined),
          title: l10n.shell_title_analytics,
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: () => context.push('/analytics'),
        ),
        AppListRow(
          leading: const Icon(Icons.notifications_outlined),
          title: l10n.shell_title_notifications,
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: () => context.push('/notifications'),
        ),
        AppListRow(
          leading: const Icon(Icons.smart_toy_outlined),
          title: l10n.settings_assistant_badge,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (unseen('assistant-deterministic')) const NewBadge(),
              const SizedBox(width: 8),
              const Icon(Icons.arrow_forward_ios, size: 16),
            ],
          ),
          onTap: () => context.push('/assistant'),
        ),
        // F3-T8 — إعلانات المنصة والدعم (عقود v3.0 §9-5): صفان في
        // الإعدادات مرآة مدخلي قائمة «المزيد» في الويب
        // (`settings.moreAnnouncements` / `settings.moreSupport`) —
        // بلا صفحة «المزيد» على الموبايل. الشارة «جديد» تظهر حتى
        // تُختم الخاصية مشاهَدة من بطاقة التعريف داخل الصفحة.
        AppListRow(
          leading: const Icon(Icons.campaign_outlined),
          title: l10n.support_announcements_title,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (unseen('platform-announcements')) const NewBadge(),
              const SizedBox(width: 8),
              const Icon(Icons.arrow_forward_ios, size: 16),
            ],
          ),
          onTap: () => context.push('/announcements'),
        ),
        AppListRow(
          leading: const Icon(Icons.support_agent_outlined),
          title: l10n.support_tickets_title,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (unseen('support-tickets')) const NewBadge(),
              const SizedBox(width: 8),
              const Icon(Icons.arrow_forward_ios, size: 16),
            ],
          ),
          onTap: () => context.push('/support'),
        ),
        // قرار مدير #180 (أمر مالك ~06:08 — شاشة مفاتيح BYOK مخفية
        // في v1 زي الويب): صف مفتاح المزوّد مخفي من الإعدادات —
        // إخفاء عرض بس؛ الشاشة (/settings/assistant-key) والمسار
        // والطبقة يفضلوا زي ما هم، بلا حذف.
        // F3-T9 — الملاحظات الواردة (عقود v3.0 §9-6): شارة غير
        // المقروء على الصف (مرآة `SideNav.tsx` في الويب — بلا
        // صفحة «المزيد»).
        AppListRow(
          leading: const Icon(Icons.feedback_outlined),
          title: l10n.feedback_page_title,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (feedbackState.isOwner && feedbackState.unreadCount > 0)
                AppBadge(
                  label: l10n.feedback_unread_title(
                    feedbackState.unreadCount,
                  ),
                  tone: AppBadgeTone.primary,
                ),
              if (feedbackState.isOwner && feedbackState.unreadCount > 0)
                const SizedBox(width: 8),
              const Icon(Icons.arrow_forward_ios, size: 16),
            ],
          ),
          onTap: () => context.push('/feedback'),
        ),
        // F3-T9 — رابط التسجيل/الحجز (عقود v3.0 §9-7): صف في
        // الإعدادات مرآة بطاقة الويب `EnrolLinkCard` (تعيش في
        // الإعدادات هناك — بلا صفحة «المزيد»).
        if (isOwner)
        AppListRow(
          leading: const Icon(Icons.link_outlined),
          title: l10n.enrol_card_title,
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: () => context.push('/enrol'),
        ),
        // مداخل فهرس البيانات في الويب: سجل النشاط واستيراد
        // الطلاب والتصدير (التصدير يعيش في شاشة النسخ هنا —
        // الويب له صفحة /export منفصلة).
        AppListRow(
          leading: const Icon(Icons.history_outlined),
          title: l10n.settings_more_activity_log,
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: () => context.push('/activity'),
        ),
        AppListRow(
          leading: const Icon(Icons.upload_file_outlined),
          title: l10n.settings_more_import_students,
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: () => context.push('/students/import'),
        ),
        AppListRow(
          leading: const Icon(Icons.download_outlined),
          title: l10n.settings_more_export_data,
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: () => context.push('/backup'),
        ),
        // F2-T6 — النسخ الاحتياطي والتصدير (عقود v2.3): صف في
        // الإعدادات (حيث يعيش تلميح النسخة) — لا صفحة «المزيد».
        AppListRow(
          leading: const Icon(Icons.backup_outlined),
          title: l10n.settings_backup,
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: () => context.push('/backup'),
        ),
        // F3-T5 — الصفحة العامة (عقود v3.3 §9-3): صف في
        // الإعدادات مرآة بطاقة الويب `ProfileSettingsCard`
        // (عنوانها `profile.cardTitle` + تلميحها `profile.cardHint`
        // — بلا صفحة «المزيد»). تلميح القفل يظهر داخل شاشة
        // الإدارة نفسها (الاستحقاق يقرأ هناك من PlanRepository).
        if (isOwner)
        AppListRow(
          leading: const Icon(Icons.person_outline),
          title: l10n.profile_card_title,
          subtitle: l10n.profile_card_hint,
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: () => context.push('/profile-page'),
        ),
        // إدارة الفريق: الصف للمالك فقط مرآة فهرس الويب
        // (ownTeacher && isOwnerWorkspace) — بوابة المالك داخل
        // الشاشة نفسها تبقى دفاعًا ثانيًا.
        if (isOwner)
        AppListRow(
          leading: const Icon(Icons.group_outlined),
          title: l10n.settings_section_team,
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: () => context.push('/settings/team'),
        ),
        // F3-T12 — المراكز (عقود v3.4 §9-9): صف في الإعدادات
        // (لا تبويب خامس ولا صفحة «المزيد»). مدخل الباقة يعيش وحده
        // في منطقة الأقسام عبر `SettingsPlanSection` — بلا صف ثانٍ
        // هنا (QA #186 حاجب 1: التكرار السابق حُذف).
        AppListRow(
          leading: const Icon(Icons.groups_outlined),
          title: l10n.settings_section_centres,
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: () => context.push('/settings/centres'),
        ),
        // F3-T7 — أدمن المنصة (عقود §9-4 v3.9): الصف يظهر بس لما
        // `isPlatformAdmin()` ترجع true (إخفاء عرض — الـRPC هو
        // التفويض، والبوابة الكاملة داخل الشاشة نفسها). أي فشل
        // في الفحص ⇒ الصف مخفي (يفشل مغلقًا).
        if (ref.watch(platformAdminEntryProvider).valueOrNull ?? false)
          AppListRow(
            leading: const Icon(Icons.shield_outlined),
            title: l10n.platform_admin_page_title,
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => context.push('/platform-admin'),
          ),
        // F3-T16 — سجل أخطاء التطبيق (عقود v3.10 §9-12 و): صف
        // «سجل أخطاء التطبيق» (/settings/errors) مخفي في v1
        // بقرار مالك 2026-11-30 (الأسطح «المخفية خالص») — إخفاء
        // عرض فقط بنمط #182: الشاشة والمسار وطبقة المُرسِل/
        // القارئ كاملة، والصف وحده لا يُرسم هنا حتى قرار الإظهار.
      ],
    );
  }
}
