import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/features/export/data/export_repository.dart';
import 'package:mister/features/export/data/export_repository_impl.dart';
import 'package:mister/features/export/domain/csv_tables.dart';
import 'package:mister/features/students/import/data/import_share_service.dart';
import 'package:mister/l10n/app_localizations.dart';

/// مستودع التصدير الحقيقي.
final exportRepositoryProvider = Provider<ExportRepository>(
  (ref) => ExportRepositoryImpl(
    ref.watch(supabaseServiceProvider),
    ref.watch(studentsRepositoryProvider),
  ),
);

/// حالة شاشة التصدير والاستيراد السريع.
class ExportViewState {
  const ExportViewState({
    this.busyKind,
    this.message,
    this.errorKind,
    this.importing = false,
    this.importMessage,
    this.importErrors = const [],
  });

  /// النوع الجاري تصديره الآن (زرّه يعرض «بيتجهّز» ويُعطَّل).
  final CsvKind? busyKind;

  /// رسالة نجاح آخر تصدير.
  final String? message;

  /// نوع آخر تصدير فشل (لإعادة المحاولة على نفس النوع).
  final CsvKind? errorKind;

  final bool importing;
  final String? importMessage;
  final List<String> importErrors;

  ExportViewState copyWith({
    CsvKind? busyKind,
    String? message,
    CsvKind? errorKind,
    bool? importing,
    String? importMessage,
    List<String>? importErrors,
    bool clearBusy = false,
    bool clearMessage = false,
    bool clearError = false,
    bool clearImport = false,
  }) {
    return ExportViewState(
      busyKind: clearBusy ? null : (busyKind ?? this.busyKind),
      message: clearMessage ? null : (message ?? this.message),
      errorKind: clearError ? null : (errorKind ?? this.errorKind),
      importing: importing ?? this.importing,
      importMessage: clearImport ? null : (importMessage ?? this.importMessage),
      importErrors:
          clearImport ? const [] : (importErrors ?? this.importErrors),
    );
  }
}

class ExportViewModel extends Notifier<ExportViewState> {
  @override
  ExportViewState build() => const ExportViewState();

  /// تصدير جدول واحد: بناء الملف ثم مشاركته عبر ورقة المشاركة (بديل
  /// التنزيل في المتصفح). الزر في الواجهة يبقى بنص الويب «تنزيل».
  Future<void> exportCsv(
    CsvKind kind,
    ExportLabels labels,
    String label,
    String Function(String?) methodLabel,
    String Function(String?) statusLabel,
    AppLocalizations l10n,
  ) async {
    if (state.busyKind != null) return;
    state = state.copyWith(
      busyKind: kind,
      clearMessage: true,
      clearError: true,
    );
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final file = await ref.read(exportRepositoryProvider).buildCsv(
            teacherId: teacherId,
            kind: kind,
            labels: labels,
            methodLabel: methodLabel,
            statusLabel: statusLabel,
            now: DateTime.now(),
          );
      final outcome = await ref.read(importShareServiceProvider).shareBytesFile(
            filename: file.filename,
            bytes: utf8.encode(file.content),
            mimeType: 'text/csv',
          );
      state = state.copyWith(
        clearBusy: true,
        message: outcome == ImportShareOutcome.shared
            ? l10n.export_exportDownloaded(
                label,
                file.rowCount,
                file.filename,
              )
            : null,
      );
    } catch (_) {
      state = state.copyWith(clearBusy: true, errorKind: kind);
    }
  }

  /// استيراد سريع من نص — كل سطر «الاسم, الموبايل, المجموعة».
  Future<void> quickImport(String text, AppLocalizations l10n) async {
    if (state.importing || text.trim().isEmpty) return;
    state = state.copyWith(importing: true, clearImport: true);
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final result = await ref.read(exportRepositoryProvider).quickImport(
            teacherId: teacherId,
            text: text,
            guardianDefaultPrefix:
                l10n.export_settingsApiGuardianDefault('').trim(),
          );
      final parts = <String>[l10n.export_importCreated(result.created)];
      if (result.enrolled > 0) {
        parts.add(l10n.export_importEnrolled(result.enrolled));
      }
      if (result.skippedLines > 0) {
        parts.add(l10n.export_importSkipped(result.skippedLines));
      }
      if (result.errors.isNotEmpty) {
        parts.add(l10n.export_importFailedLines(result.errors.length));
      }
      state = state.copyWith(
        importing: false,
        importMessage: parts.join(l10n.export_joinSeparator),
        importErrors: result.errors,
      );
    } catch (_) {
      state = state.copyWith(
        importing: false,
        importErrors: [l10n.export_importFailed],
      );
    }
  }
}

final exportViewModelProvider =
    NotifierProvider<ExportViewModel, ExportViewState>(ExportViewModel.new);

/// هل المستخدم الحالي مالك الحساب؟ (مرآة `ownerOnly` في الويب — الجداول
/// المصدَّرة تشمل بيانات مالية محجوبة عن المساعد في RLS نفسها.)
final exportIsOwnerProvider = FutureProvider<bool>((ref) async {
  final workspace =
      await ref.read(teacherRepositoryProvider).currentWorkspace();
  final uid = ref.read(authGatewayProvider).currentUserId;
  return uid != null && workspace.ownerUserId == uid;
});
