import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/supabase_service.dart' show AppConfig;
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart';
import 'package:mister/features/settings/ui/settings_sections.dart';
import 'package:mister/features/settings/ui/settings_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة «هوية السنتر» — مرآة مسار الويب `/settings/brand`
/// (`BrandPage`): الشعار فوري بحفظ مستقل، والاسم ولون اللهجة بحفظ
/// واحد أسفل الصفحة، زي بطاقة الويب حرفيًا.
class SettingsBrandView extends ConsumerStatefulWidget {
  const SettingsBrandView({super.key});

  @override
  ConsumerState<SettingsBrandView> createState() => _SettingsBrandViewState();
}

class _SettingsBrandViewState extends ConsumerState<SettingsBrandView> {
  final _name = TextEditingController();
  final _accent = TextEditingController();
  Color? _accentColor;
  String? _accentHex;
  TeacherSettings? _loaded;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) ref.read(settingsViewModelProvider.notifier).load();
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _accent.dispose();
    super.dispose();
  }

  void _populate(TeacherSettings settings) {
    if (identical(_loaded?.updatedAt, settings.updatedAt)) return;
    _loaded = settings;
    _name.text = settings.brandName ?? '';
    _accent.text = settings.brandAccent ?? '';
    _accentColor = parseAccentColor(settings.brandAccent);
    _accentHex = (settings.brandAccent ?? '').trim().isEmpty
        ? null
        : settings.brandAccent;
  }

  Future<void> _save() async {
    final loaded = _loaded;
    if (loaded == null || _saving) return;
    setState(() => _saving = true);
    final l10n = AppLocalizations.of(context);
    try {
      await ref.read(settingsViewModelProvider.notifier).saveAll(
            TeacherSettingsInput(
              whatsappTemplate: loaded.whatsappTemplate,
              centerSharePercent: loaded.centerSharePercent,
              reminderMinutes: loaded.reminderMinutes,
              theme: loaded.theme,
              brandName: _name.text.trim(),
              brandLogoPath: loaded.brandLogoPath,
              brandAccent: _accent.text.trim(),
              pushDailyDigestEnabled: loaded.pushDailyDigestEnabled,
              pushDailyDigestTime: loaded.pushDailyDigestTime,
              printFont: loaded.printFont,
            ),
            PortalAccessSettings.fromSettings(loaded),
          );
      if (mounted) showAppToast(context, l10n.settings_brand_saved);
    } on AppError {
      if (mounted) showAppToast(context, l10n.settings_brand_save_failed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(settingsViewModelProvider);
    final settingsState = state.settings;

    final Widget body;
    if (settingsState is UiData<TeacherSettings>) {
      _populate(settingsState.value);
      final settings = settingsState.value;
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsBrandSection(
            carded: true,
            nameController: _name,
            accentController: _accent,
            accentColor: _accentColor,
            onAccentChanged: () => setState(
              () => _accentColor = parseAccentColor(_accent.text),
            ),
            logoPath: settings.brandLogoPath,
            logoUrl: brandLogoPublicUrl(
              AppConfig.supabaseUrl,
              settings.brandLogoPath,
            ),
            logoBusy: state.logoBusy,
            onUploadLogo: () =>
                ref.read(settingsViewModelProvider.notifier).uploadLogo(),
            onRemoveLogo: () =>
                ref.read(settingsViewModelProvider.notifier).removeLogo(),
            accentValue: _accentHex,
            onAccentSelected: (hex) => setState(() {
              _accentHex = hex;
              _accent.text = hex ?? '';
              _accentColor = parseAccentColor(hex);
            }),
            footer: AppButton(
              label: l10n.settings_save_brand,
              onPressed: _saving ? null : _save,
            ),
          ),
        ],
      );
    } else if (settingsState is UiError<TeacherSettings>) {
      body = ErrorState(
        message: l10n.settings_digest_load_failed,
        onRetry: ref.read(settingsViewModelProvider.notifier).load,
      );
    } else {
      body = const LoadingState();
    }

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 24),
          child: body,
        ),
      ),
    );
  }
}
