import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart';
import 'package:mister/features/settings/ui/settings_sections.dart';
import 'package:mister/features/settings/ui/settings_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة «خط طباعة المستندات» — مرآة مسار الويب `/settings/print-font`
/// (`PrintFontCard`): قائمة مغلقة وخط المعاينة، والحفظ فوري عند
/// الاختيار بكتابة جزئية لعمود `print_font` وحده.
class SettingsPrintFontView extends ConsumerStatefulWidget {
  const SettingsPrintFontView({super.key});

  @override
  ConsumerState<SettingsPrintFontView> createState() =>
      _SettingsPrintFontViewState();
}

class _SettingsPrintFontViewState extends ConsumerState<SettingsPrintFontView> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) ref.read(settingsViewModelProvider.notifier).load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(settingsViewModelProvider);
    final settingsState = state.settings;

    ref.listen(settingsViewModelProvider, (prev, next) {
      final key = next.noticeKey;
      if (key == 'settings_settings_saved' && !next.noticeError) {
        showAppToast(context, l10n.settings_print_font_saved);
      }
      if (key != null && next.noticeError) {
        showAppToast(
          context,
          localizeAppError(
            l10n,
            AppError(kind: AppErrorKind.validation, arbKey: key),
          ),
        );
      }
    });

    final Widget body;
    if (settingsState is UiData<TeacherSettings>) {
      body = SettingsPrintFontSection(
        value: settingsState.value.printFont,
        onChanged: (font) =>
            ref.read(settingsViewModelProvider.notifier).setPrintFont(font),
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
