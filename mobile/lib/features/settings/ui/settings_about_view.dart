import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/features/settings/ui/settings_sections.dart';

/// شاشة «حول التطبيق» — مرآة مسار الويب `/settings/about`
/// (`AboutPage` في `CardPages.tsx`): صفحة فرعية فيها اسم التطبيق
/// وسطر ختم الإصدار، بلا أي إعداد قابل للتغيير.
class SettingsAboutView extends ConsumerWidget {
  const SettingsAboutView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsetsDirectional.fromSTEB(16, 8, 16, 24),
          child: SettingsAboutSection(),
        ),
      ),
    );
  }
}
