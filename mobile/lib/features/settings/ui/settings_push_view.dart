import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/push/ui/push_subscription_section.dart';
import 'package:mister/features/settings/ui/widgets/settings_sub_page_header.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart';
import 'package:mister/features/settings/ui/settings_sections.dart';
import 'package:mister/features/settings/ui/settings_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة «إشعارات Push» — مرآة مسار الويب `/settings/push`
/// (`PushPage` في `CardPages.tsx`): صفحة فرعية فيها بطاقة الاشتراك
/// (PushSubscriptionSection) ثم «الملخص اليومي» بنفس ترتيب الويب
/// وبكتابة فورية مستهدفة (`updateDigest`)، لا حفظ نموذج كامل.
class SettingsPushView extends ConsumerStatefulWidget {
  const SettingsPushView({super.key});

  @override
  ConsumerState<SettingsPushView> createState() => _SettingsPushViewState();
}

class _SettingsPushViewState extends ConsumerState<SettingsPushView> {
  final _digestTime = TextEditingController();
  bool _digestEnabled = true;
  bool _populated = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) ref.read(settingsViewModelProvider.notifier).load();
    });
  }

  @override
  void dispose() {
    _digestTime.dispose();
    super.dispose();
  }

  void _populate(TeacherSettings settings) {
    _digestEnabled = settings.pushDailyDigestEnabled;
    _digestTime.text = settings.pushDailyDigestTime;
    _populated = true;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(settingsViewModelProvider);
    final vm = ref.read(settingsViewModelProvider.notifier);

    ref.listen(settingsViewModelProvider, (prev, next) {
      final settingsState = next.settings;
      if (settingsState is UiData<TeacherSettings> &&
          (!_populated ||
              _populatedAt != settingsState.value.updatedAt)) {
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
          const PushSubscriptionSection(),
          const SizedBox(height: 20),
          const Divider(),
          const SizedBox(height: 20),
          SettingsDigestSection(
            enabled: _digestEnabled,
            onEnabledChanged: (value) {
              setState(() => _digestEnabled = value);
              vm.setDigest(
                enabled: value,
                time: _digestTime.text.trim(),
              );
            },
            timeController: _digestTime,
            lastSentOn: settingsState.value.pushDailyDigestLastSentOn,
          ),
        ],
      );
    } else if (settingsState is UiError<TeacherSettings>) {
      body = Center(
        child: ErrorState(
          message: l10n.settings_digest_load_failed,
          onRetry: vm.load,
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
                title: l10n.settings_push_title,
                icon: Icons.notifications_none,
              ),
              // الويب يلفّ البطاقة كلها (الاشتراك + الملخص) في كارت واحد.
              AppCard(child: body),
            ],
          ),
        ),
      ),
    );
  }

  DateTime? _populatedAt;
}
