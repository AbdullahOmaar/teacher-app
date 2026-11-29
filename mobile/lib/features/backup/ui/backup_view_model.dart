import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/backup/data/backup_share_service.dart';
import 'package:mister/features/backup/domain/models/backup.dart';

/// نظرة عامة للشاشة: الدور + آخر تصدير.
class BackupOverview {
  const BackupOverview({required this.isOwner, required this.lastExportAt});

  final bool isOwner;
  final DateTime? lastExportAt;
}

/// نجاح تصدير واحد — الـView تترجمه (نفس نمط `settings_backup_downloaded`
/// / `settings_export_downloaded` في الويب).
class BackupSuccess {
  const BackupSuccess.json({
    required this.rowCount,
    required this.tableCount,
    required this.filename,
  }) : kind = null;

  const BackupSuccess.csv({
    required this.kind,
    required this.rowCount,
    required this.filename,
  }) : tableCount = null;

  /// null = نسخة JSON كاملة؛ غيره = نوع CSV (تسميته تُحلّ في الـView
  /// من ARB).
  final CsvKind? kind;
  final int rowCount;
  final int? tableCount;
  final String filename;
}

class BackupState {
  const BackupState({
    this.overview = const UiState.loading(),
    this.busy = false,
    this.busyKind,
    this.success,
    this.errorKey,
    this.errorKind,
  });

  /// النظرة العامة (أو خطأ تحميل inline).
  final UiState<BackupOverview> overview;

  /// تصدير جارٍ (JSON أو CSV).
  final bool busy;

  /// نوع CSV الجاري بناؤه (null = النسخة JSON).
  final CsvKind? busyKind;

  /// آخر نجاح — يُصفّر عند بدء تصدير جديد.
  final BackupSuccess? success;

  /// مفتاح ARB لخطأ آخر أمر — الـView تترجمه عبر `localizeAppError`.
  final String? errorKey;

  /// نطاق الخطأ: null = أمر النسخة JSON، غيره = نوع CSV الذي فشل
  /// (الخطأ يظهر داخل بطاقته كما في الويب).
  final CsvKind? errorKind;

  BackupState copyWith({
    UiState<BackupOverview>? overview,
    bool? busy,
    CsvKind? busyKind,
    bool clearBusyKind = false,
    BackupSuccess? success,
    bool clearSuccess = false,
    String? errorKey,
    bool clearErrorKey = false,
    CsvKind? errorKind,
    bool clearErrorKind = false,
  }) =>
      BackupState(
        overview: overview ?? this.overview,
        busy: busy ?? this.busy,
        busyKind: clearBusyKind ? null : (busyKind ?? this.busyKind),
        success: clearSuccess ? null : (success ?? this.success),
        errorKey: clearErrorKey ? null : (errorKey ?? this.errorKey),
        errorKind: clearErrorKind ? null : (errorKind ?? this.errorKind),
      );
}

/// فيوموديل شاشة النسخ الاحتياطي (F2-T6 — عقود v2.3).
///
/// التدفق مرآة خطافات الويب (`useDownloadBackup`/`useExportCsv`):
/// بناء → مشاركة → (عند نجاح المشاركة فقط) تحديث `last_export_at` →
/// إعادة تحميل النظرة. إلغاء ورقة المشاركة من المستخدم لا يحدّث
/// شيئًا ولا يُظهر خطأ؛ وفشل تحديث الطابع لا يلغي نجاح التصدير
/// نفسه (التنبيه يبقى ظاهرًا حتى التصدير التالي — السلوك الآمن
/// في الويب).
class BackupViewModel extends Notifier<BackupState> {
  @override
  BackupState build() {
    Future.microtask(load);
    return const BackupState();
  }

  Future<void> load() async {
    state = state.copyWith(overview: const UiState.loading());
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final repo = ref.read(backupRepositoryProvider);
      final isOwner = await repo.isOwner(teacherId);
      final lastExportAt = await repo.lastExportAt(teacherId);
      state = state.copyWith(
        overview: UiState.data(
          BackupOverview(isOwner: isOwner, lastExportAt: lastExportAt),
        ),
      );
    } on AppError catch (e) {
      state = state.copyWith(overview: UiState.error(e));
    } catch (_) {
      state = state.copyWith(overview: UiState.error(AppError.unknown()));
    }
  }

  /// تنزيل النسخة JSON الكاملة ومشاركتها.
  Future<void> downloadJson() async {
    if (state.busy) return;
    state = state.copyWith(
      busy: true,
      clearBusyKind: true,
      clearSuccess: true,
      clearErrorKey: true,
      clearErrorKind: true,
    );
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final repo = ref.read(backupRepositoryProvider);
      final file = await repo.exportJson(teacherId);
      final outcome = await ref
          .read(backupShareServiceProvider)
          .shareTextFile(
            filename: file.filename,
            content: file.content,
            mimeType: 'application/json',
          );
      if (outcome == ShareOutcome.dismissed) {
        state = state.copyWith(busy: false);
        return;
      }
      if (outcome == ShareOutcome.unavailable) {
        state = state.copyWith(
          busy: false,
          errorKey: 'settings_backup_create_failed',
        );
        return;
      }
      await _noteSuccessfulExport(teacherId);
      state = state.copyWith(
        busy: false,
        success: BackupSuccess.json(
          rowCount: file.rowCount,
          tableCount: file.tableCount,
          filename: file.filename,
        ),
      );
    } on AppError catch (e) {
      state = state.copyWith(busy: false, errorKey: e.arbKey);
    } catch (_) {
      state = state.copyWith(
        busy: false,
        errorKey: AppError.unknown().arbKey,
      );
    }
  }

  /// تصدير CSV لنوع واحد ومشاركته — الملف كاملًا من الريبو
  /// (`CsvDownload` في عقد §8-7)؛ والفيوموديل ينسّق المشاركة
  /// واللمس وإعادة التحميل فقط.
  Future<void> exportCsv(CsvKind kind) async {
    if (state.busy) return;
    state = state.copyWith(
      busy: true,
      busyKind: kind,
      clearSuccess: true,
      clearErrorKey: true,
      clearErrorKind: true,
    );
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final repo = ref.read(backupRepositoryProvider);
      final file = await repo.exportCsv(teacherId, kind);
      final outcome = await ref
          .read(backupShareServiceProvider)
          .shareTextFile(
            filename: file.filename,
            content: file.content,
            mimeType: 'text/csv',
          );
      if (outcome == ShareOutcome.dismissed) {
        state = state.copyWith(busy: false, clearBusyKind: true);
        return;
      }
      if (outcome == ShareOutcome.unavailable) {
        state = state.copyWith(
          busy: false,
          clearBusyKind: true,
          errorKey: 'settings_export_create_failed',
          errorKind: kind,
        );
        return;
      }
      await _noteSuccessfulExport(teacherId);
      state = state.copyWith(
        busy: false,
        clearBusyKind: true,
        success: BackupSuccess.csv(
          kind: kind,
          rowCount: file.rowCount,
          filename: file.filename,
        ),
      );
    } on AppError catch (e) {
      state = state.copyWith(
        busy: false,
        clearBusyKind: true,
        errorKey: e.arbKey,
        errorKind: kind,
      );
    } catch (_) {
      state = state.copyWith(
        busy: false,
        clearBusyKind: true,
        errorKey: AppError.unknown().arbKey,
        errorKind: kind,
      );
    }
  }

  /// بعد نجاح أي تصدير: تحديث `last_export_at` ثم إعادة تحميل
  /// النظرة (فشل التحديث لا يلغي نجاح التصدير — يُبتلَع عمدًا
  /// كما في `useAfterSuccessfulExport` في الويب).
  Future<void> _noteSuccessfulExport(String teacherId) async {
    try {
      await ref.read(backupRepositoryProvider).touchLastExportAt(teacherId);
    } catch (_) {
      // طابع فاشل ≠ تصدير فاشل — التنبيه يبقى حتى التصدير التالي.
    }
    await load();
  }
}

/// مزوّد الفيوموديل — يُتجاوَز في الاختبارات مع باقي الريبو.
final backupViewModelProvider =
    NotifierProvider<BackupViewModel, BackupState>(BackupViewModel.new);
