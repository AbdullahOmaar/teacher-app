import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/page_tool_bar.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart';
import 'package:mister/features/settings/ui/settings_sections.dart';
import 'package:mister/features/settings/ui/settings_view_model.dart';
import 'package:mister/features/settings/ui/widgets/settings_sub_page_header.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة «إعدادات التطبيق» — مرآة مسار الويب `/settings/app`
/// (`AppSettingsPage.tsx`): قالب رسالة الإيصال + نسبة السنتر +
/// التذكير قبل الحصة + المظهر، بزر حفظ واحد. نفس الأقسام المستخدمة
/// في `/settings` (مصدر واحد) — لا نسخ جديد للنصوص.
class SettingsAppView extends ConsumerStatefulWidget {
  const SettingsAppView({super.key});

  @override
  ConsumerState<SettingsAppView> createState() => _SettingsAppViewState();
}

class _SettingsAppViewState extends ConsumerState<SettingsAppView> {
  final _template = TextEditingController();
  final _centreShare = TextEditingController();
  int _reminderMinutes = 30;
  ThemeMode _themeMode = ThemeMode.system;
  bool _populated = false;
  DateTime? _populatedAt;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) ref.read(settingsViewModelProvider.notifier).load();
    });
  }

  @override
  void dispose() {
    _template.dispose();
    _centreShare.dispose();
    super.dispose();
  }

  void _populate(TeacherSettings settings) {
    _template.text = settings.whatsappTemplate;
    _centreShare.text = settings.centerSharePercent.toStringAsFixed(0);
    _reminderMinutes = settings.reminderMinutes;
    _themeMode = switch (settings.theme) {
      SettingsTheme.light => ThemeMode.light,
      SettingsTheme.dark => ThemeMode.dark,
      SettingsTheme.auto => ThemeMode.system,
    };
    _populated = true;
  }

  Future<void> _save(TeacherSettings settings) async {
    final l10n = AppLocalizations.of(context);
    final share = double.tryParse(_centreShare.text.trim());
    await ref.read(settingsViewModelProvider.notifier).save(
          TeacherSettingsInput(
            whatsappTemplate: _template.text,
            centerSharePercent: share ?? double.nan,
            reminderMinutes: _reminderMinutes,
            theme: switch (_themeMode) {
              ThemeMode.light => SettingsTheme.light,
              ThemeMode.dark => SettingsTheme.dark,
              _ => SettingsTheme.auto,
            },
            brandName: settings.brandName,
            brandLogoPath: settings.brandLogoPath,
            brandAccent: settings.brandAccent,
            pushDailyDigestEnabled: settings.pushDailyDigestEnabled,
            pushDailyDigestTime: settings.pushDailyDigestTime,
            printFont: settings.printFont,
          ),
        );
    if (!mounted) return;
    final state = ref.read(settingsViewModelProvider);
    if (state.noticeError) {
      final key = state.noticeKey;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            key == null
                ? l10n.common_unexpected_error
                : localizeErrorKey(l10n, key),
          ),
        ),
      );
    } else if (state.saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.settings_settings_saved)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(settingsViewModelProvider);

    ref.listen(settingsViewModelProvider, (prev, next) {
      final settingsState = next.settings;
      if (settingsState is UiData<TeacherSettings> &&
          (!_populated || _populatedAt != settingsState.value.updatedAt)) {
        _populatedAt = settingsState.value.updatedAt;
        setState(() => _populate(settingsState.value));
      }
    });

    final settingsState = state.settings;
    final Widget body;
    if (settingsState is UiData<TeacherSettings>) {
      if (!_populated) _populate(settingsState.value);
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsMoneySection(
            templateController: _template,
            centreShareController: _centreShare,
            reminderMinutes: _reminderMinutes,
            onReminderChanged: (value) =>
                setState(() => _reminderMinutes = value),
          ),
          const SizedBox(height: 20),
          const Divider(),
          const SizedBox(height: 20),
          PageToolBar(title: l10n.settings_theme_label),
          const SizedBox(height: 8),
          SegmentedButton<ThemeMode>(
            segments: [
              ButtonSegment(
                value: ThemeMode.system,
                label: Text(l10n.settings_settings_api_theme_auto),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                label: Text(l10n.settings_settings_api_theme_light),
              ),
              ButtonSegment(
                value: ThemeMode.dark,
                label: Text(l10n.settings_settings_api_theme_dark),
              ),
            ],
            selected: {_themeMode},
            onSelectionChanged: (value) =>
                setState(() => _themeMode = value.first),
          ),
          const SizedBox(height: 24),
          AppButton(
            label: l10n.settings_save,
            loading: state.saving,
            onPressed: state.saving
                ? null
                : () => _save(settingsState.value),
          ),
        ],
      );
    } else if (settingsState is UiError<TeacherSettings>) {
      body = Center(
        child: ErrorState(
          message: localizeAppError(l10n, settingsState.error),
          onRetry: ref.read(settingsViewModelProvider.notifier).load,
        ),
      );
    } else {
      body = const LoadingState();
    }

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SettingsSubPageHeader(
                title: l10n.settings_section_app,
                icon: Icons.tune,
              ),
              body,
            ],
          ),
        ),
      ),
    );
  }
}
