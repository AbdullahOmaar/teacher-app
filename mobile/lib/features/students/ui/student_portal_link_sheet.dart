import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/data/supabase_service.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/atrisk/domain/whatsapp.dart';
import 'package:mister/features/students/domain/models/student.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

enum StudentPortalLinkKind { guardian, student }

/// ورقة رابط بوابة (ولي أمر/طالب) من ملف الطالب — توليد للمالك
/// فقط فوق `PortalRepository` القائم، الرابط الخام يُعرض مرة
/// واحدة (نسخ/واتساب)، والقائمة النشطة قابلة للإلغاء.
Future<void> showStudentPortalLinkSheet(
  BuildContext context, {
  required Student student,
  required StudentPortalLinkKind kind,
  required bool isOwner,
}) {
  return showAppSheet<void>(
    context,
    child: _StudentPortalLinkSheet(
      student: student,
      kind: kind,
      isOwner: isOwner,
    ),
  );
}

class _TokenRow {
  const _TokenRow(this.id, this.expiresAt, this.revokedAt);
  final String id;
  final String expiresAt;
  final String? revokedAt;
}

class _StudentPortalLinkSheet extends ConsumerStatefulWidget {
  const _StudentPortalLinkSheet({
    required this.student,
    required this.kind,
    required this.isOwner,
  });

  final Student student;
  final StudentPortalLinkKind kind;
  final bool isOwner;

  @override
  ConsumerState<_StudentPortalLinkSheet> createState() =>
      _StudentPortalLinkSheetState();
}

class _StudentPortalLinkSheetState
    extends ConsumerState<_StudentPortalLinkSheet> {
  List<_TokenRow> _tokens = const [];
  bool _loaded = false;
  bool _generating = false;
  String? _link;
  String? _error;

  bool get _isGuardian => widget.kind == StudentPortalLinkKind.guardian;

  String? get _effectivePhone => _isGuardian
      ? (widget.student.guardianPhone ?? widget.student.phone)
      : (widget.student.phone ?? widget.student.guardianPhone);

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final repo = ref.read(portalRepositoryProvider);
      final rows = _isGuardian
          ? (await repo.guardianTokens(teacherId, studentId: widget.student.id))
              .map((t) => _TokenRow(t.id, t.expiresAt, t.revokedAt))
              .toList()
          : (await repo.studentTokens(teacherId, studentId: widget.student.id))
              .map((t) => _TokenRow(t.id, t.expiresAt, t.revokedAt))
              .toList();
      if (mounted) {
        setState(() {
          _tokens = rows;
          _loaded = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  Future<void> _generate() async {
    final l10n = AppLocalizations.of(context);
    final origin = AppConfig.webOrigin;
    if (origin.isEmpty) {
      setState(() => _error = l10n.students_portal_link_unavailable);
      return;
    }
    setState(() {
      _generating = true;
      _error = null;
    });
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final repo = ref.read(portalRepositoryProvider);
      final raw = _isGuardian
          ? (await repo.createGuardianToken(teacherId, widget.student.id))
              .rawToken
          : (await repo.createStudentToken(teacherId, widget.student.id))
              .rawToken;
      final link = _isGuardian
          ? '$origin/portal?student=${widget.student.id}&t=$raw'
          : '$origin/student-portal?t=$raw';
      if (mounted) {
        setState(() {
          _generating = false;
          _link = link;
        });
      }
      await _load();
    } on AppError catch (e) {
      if (mounted) {
        setState(() {
          _generating = false;
          _error = localizeAppError(l10n, e);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _generating = false;
          _error = l10n.students_portal_link_unavailable;
        });
      }
    }
  }

  Future<void> _revoke(String tokenId) async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final repo = ref.read(portalRepositoryProvider);
      if (_isGuardian) {
        await repo.revokeGuardianToken(teacherId, tokenId);
      } else {
        await repo.revokeStudentToken(teacherId, tokenId);
      }
      await _load();
    } catch (_) {
      if (mounted) {
        showAppToast(
          context,
          AppLocalizations.of(context).students_portal_link_unavailable,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final generateDisabled = !widget.isOwner ||
        _generating ||
        (_isGuardian && (_effectivePhone ?? '').isEmpty);
    return AppSheetScaffold(
      title: _isGuardian
          ? l10n.students_detail_portal_btn
          : l10n.students_detail_student_portal_btn,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!widget.isOwner) ...[
            FormError(message: l10n.students_portal_link_owner_only),
            const SizedBox(height: 12),
          ],
          if (_link != null) ...[
            SelectableText(_link!),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: l10n.exams_panel_copy,
                    icon: Icons.copy_outlined,
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: _link!));
                      if (context.mounted) {
                        showAppSuccessToast(context, l10n.exams_panel_copy_link_toast);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton(
                    label: l10n.students_detail_whatsapp_btn,
                    variant: AppButtonVariant.soft,
                    onPressed: buildWaLink(_effectivePhone) == null
                        ? null
                        : () => launchUrl(
                              Uri.parse(
                                '${buildWaLink(_effectivePhone)}'
                                '?text=${Uri.encodeComponent(_link!)}',
                              ),
                              mode: LaunchMode.externalApplication,
                            ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          AppButton(
            label: l10n.students_detail_portal_btn,
            icon: Icons.link,
            full: true,
            loading: _generating,
            onPressed: generateDisabled ? null : _generate,
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            FormError(message: _error!),
          ],
          const SizedBox(height: 16),
          if (!_loaded)
            const Center(child: CircularProgressIndicator())
          else
            for (final t in _tokens)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(child: Text(t.expiresAt)),
                    if (t.revokedAt != null)
                      AppBadge(
                        label: l10n.students_badge_paused,
                        tone: AppBadgeTone.warn,
                      )
                    else
                      IconButton(
                        tooltip: l10n.groups_cancel,
                        icon: const Icon(Icons.link_off),
                        onPressed: widget.isOwner ? () => _revoke(t.id) : null,
                      ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
