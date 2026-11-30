import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/list_row.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';
import 'package:mister/features/settings/ui/centres_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة المراكز — مرآة `CentresPage` + `CentresSection` في الويب
/// (§9-9 v3.4 — F3-T12): قوائم المملوكة/العضويات + التبديل +
/// نموذج إنشاء سنتر جديد. بلا عناوين أقسام (الويب بلا عناوين —
/// الشارات تميّز الصفوف).
class CentresView extends ConsumerStatefulWidget {
  const CentresView({super.key});

  @override
  ConsumerState<CentresView> createState() => _CentresViewState();
}

class _CentresViewState extends ConsumerState<CentresView> {
  final _nameController = TextEditingController();
  bool _canCreate = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(centresViewModelProvider);
    final vm = ref.read(centresViewModelProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settings_section_centres)),
      body: switch (state.status) {
        UiLoading<CentresData>() || UiInitial<CentresData>() =>
          const LoadingState(),
        UiError<CentresData>(:final error) => Center(
            child: ErrorState(
              message: localizeAppError(l10n, error),
              onRetry: vm.load,
            ),
          ),
        UiData<CentresData>(:final value) => _CentresBody(
            data: value,
            state: state,
            nameController: _nameController,
            canCreate: _canCreate,
            onNameChanged: (text) {
              final canCreate = text.trim().isNotEmpty;
              if (canCreate != _canCreate) {
                setState(() => _canCreate = canCreate);
              }
            },
            onSwitch: (id) async {
              if (await vm.switchTo(id) && context.mounted) {
                context.go('/');
              }
            },
            onCreate: () async {
              if (await vm.create(_nameController.text) &&
                  context.mounted) {
                context.go('/');
              }
            },
          ),
      },
    );
  }
}

class _CentresBody extends StatelessWidget {
  const _CentresBody({
    required this.data,
    required this.state,
    required this.nameController,
    required this.canCreate,
    required this.onNameChanged,
    required this.onSwitch,
    required this.onCreate,
  });

  final CentresData data;
  final CentresState state;
  final TextEditingController nameController;
  final bool canCreate;
  final ValueChanged<String> onNameChanged;
  final ValueChanged<String> onSwitch;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 24),
      children: [
        Text(l10n.settings_centres_intro),
        const SizedBox(height: 16),
        if (data.owned.isNotEmpty || data.memberships.isNotEmpty) ...[
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final teacher in data.owned)
                  _OwnedRow(
                    teacher: teacher,
                    isActive: teacher.id == data.activeId,
                    switching: state.switchingId == teacher.id,
                    onSwitch: () => onSwitch(teacher.id),
                  ),
                for (final teacher in data.memberships)
                  _MembershipRow(
                    teacher: teacher,
                    isActive: teacher.id == data.activeId,
                    switching: state.switchingId == teacher.id,
                    onSwitch: () => onSwitch(teacher.id),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        Text(
          l10n.settings_create_centre_title,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        AppTextField(
          label: l10n.settings_new_centre_name_label,
          hint: l10n.settings_new_centre_placeholder,
          controller: nameController,
          onChanged: onNameChanged,
          enabled: !state.creating,
        ),
        const SizedBox(height: 12),
        if (state.error != null) ...[
          Text(
            localizeAppError(l10n, state.error!),
            style: TextStyle(color: colors.badText),
          ),
          const SizedBox(height: 12),
        ],
        AppButton(
          label: state.creating
              ? l10n.settings_creating
              : l10n.settings_create_centre_action,
          onPressed: canCreate && !state.creating ? onCreate : null,
          loading: state.creating,
          full: true,
        ),
      ],
    );
  }
}

/// صف سنتر مملوك — الاسم (أو `centreNoName`) + شارة مالك +
/// شارة «الحالي» للنشط (مرآة `CentresSection`).
class _OwnedRow extends StatelessWidget {
  const _OwnedRow({
    required this.teacher,
    required this.isActive,
    required this.switching,
    required this.onSwitch,
  });

  final Teacher teacher;
  final bool isActive;
  final bool switching;
  final VoidCallback onSwitch;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final name = teacher.displayName.isEmpty
        ? l10n.settings_centre_no_name
        : teacher.displayName;
    return AppListRow(
      title: name,
      trailing: switching
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Wrap(
              spacing: 6,
              children: [
                AppBadge(
                  label: l10n.settings_owner_badge,
                  tone: AppBadgeTone.primary,
                ),
                if (isActive)
                  AppBadge(
                    label: l10n.settings_current_badge,
                    tone: AppBadgeTone.ok,
                  ),
              ],
            ),
      onTap: switching ? null : onSwitch,
    );
  }
}

/// صف عضوية — «مساعد عند مدرس {shortId}» + شارة مساعد
/// (مرآة `CentresSection`: النص + المعرّف المختصر في `<span
/// dir="ltr">` — هنا `Directionality` بنفس الغرض).
class _MembershipRow extends StatelessWidget {
  const _MembershipRow({
    required this.teacher,
    required this.isActive,
    required this.switching,
    required this.onSwitch,
  });

  final Teacher teacher;
  final bool isActive;
  final bool switching;
  final VoidCallback onSwitch;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return InkWell(
      onTap: switching ? null : onSwitch,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.settings_assistant_at_teacher,
                    style: theme.textTheme.bodyLarge
                        ?.copyWith(fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      shortCentreId(teacher.id),
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: context.appColors.muted),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (switching)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Wrap(
                spacing: 6,
                children: [
                  AppBadge(
                    label: l10n.settings_assistant_badge,
                    tone: AppBadgeTone.neutral,
                  ),
                  if (isActive)
                    AppBadge(
                      label: l10n.settings_current_badge,
                      tone: AppBadgeTone.ok,
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
