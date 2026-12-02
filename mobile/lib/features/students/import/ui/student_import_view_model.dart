import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/students/domain/models/bulk_import.dart';
import 'package:mister/features/students/import/data/import_share_service.dart';
import 'package:mister/features/students/import/data/student_import_service.dart';
import 'package:mister/features/students/import/domain/import_file_parser.dart';
import 'package:mister/features/students/import/domain/import_logic.dart';
import 'package:mister/features/students/ui/students_list_view_model.dart';

/// خطوات شاشة الاستيراد — مرآة شيت الويب: اختيار ← معاينة ← تم.
enum StudentImportStep { pick, preview, done }

/// حالة شاشة استيراد الطلاب من ملف (عقود v3.10 ‏§9-12 هـ).
class StudentImportViewState {
  const StudentImportViewState({
    this.refsStatus = const UiState.loading(),
    this.step = StudentImportStep.pick,
    this.existing = const [],
    this.groups = const [],
    this.usageLimit,
    this.usageUsed = 0,
    this.file,
    this.mapping = const [],
    this.classified = const [],
    this.includeOverrides = const {},
    this.selectedGroupId,
    this.parseError,
    this.parsing = false,
    this.templateBusy = false,
    this.templateError = false,
    this.importing = false,
    this.importError = false,
    this.result,
  });

  /// تحميل البيانات المرجعية (طلاب حاليون/مجموعات/استخدام).
  final UiState<bool> refsStatus;
  final StudentImportStep step;
  final List<ExistingStudentKey> existing;
  final List<Group> groups;

  /// حد الطلاب الفعّال من ملخص الاستخدام (§9-10) — null = بلا حد
  /// معروف ⇒ بلا تحذير أبدًا (لا قيم مخترعة).
  final int? usageLimit;
  final int usageUsed;

  final ParsedImportFile? file;
  final List<ImportField?> mapping;
  final List<ClassifiedRow> classified;

  /// تضمين/استبعاد يدوي لكل صف برقم الصف — الافتراضي من حالته.
  final Map<int, bool> includeOverrides;
  final String? selectedGroupId;

  /// خطأ قراءة الملف (مفتاح + وسائط) — يظهر في خطوة الاختيار.
  final ImportReason? parseError;
  final bool parsing;
  final bool templateBusy;
  final bool templateError;
  final bool importing;
  final bool importError;
  final FileImportResult? result;

  int get readyCount =>
      classified.where((c) => c.status == ImportRowStatus.ready).length;
  int get duplicateCount =>
      classified.where((c) => c.status == ImportRowStatus.duplicate).length;
  int get errorCount =>
      classified.where((c) => c.status == ImportRowStatus.error).length;

  bool get hasNameColumn => mapping.contains(ImportField.name);

  /// هل الصف مشمول في الحفظ؟ خطأ ⇒ لا؛ تجاوز يدوي؛ وإلا الجاهز فقط.
  bool isIncluded(ClassifiedRow c) {
    if (c.status == ImportRowStatus.error) return false;
    final override = includeOverrides[c.row.rowNumber];
    if (override != null) return override;
    return c.status == ImportRowStatus.ready;
  }

  int get importCount => classified.where(isIncluded).length;

  /// تحذير حد الخطة في المعاينة — عرض فقط لا حظر (الحارس خادمي).
  PlanLimitWarning? get limitWarning => planLimitWarning(
        limit: usageLimit,
        used: usageUsed,
        importCount: importCount,
      );

  StudentImportViewState copyWith({
    UiState<bool>? refsStatus,
    StudentImportStep? step,
    List<ExistingStudentKey>? existing,
    List<Group>? groups,
    int? usageLimit,
    bool clearUsageLimit = false,
    int? usageUsed,
    ParsedImportFile? file,
    List<ImportField?>? mapping,
    List<ClassifiedRow>? classified,
    Map<int, bool>? includeOverrides,
    String? selectedGroupId,
    bool clearSelectedGroup = false,
    ImportReason? parseError,
    bool clearParseError = false,
    bool? parsing,
    bool? templateBusy,
    bool? templateError,
    bool? importing,
    bool? importError,
    FileImportResult? result,
  }) =>
      StudentImportViewState(
        refsStatus: refsStatus ?? this.refsStatus,
        step: step ?? this.step,
        existing: existing ?? this.existing,
        groups: groups ?? this.groups,
        usageLimit: clearUsageLimit ? null : (usageLimit ?? this.usageLimit),
        usageUsed: usageUsed ?? this.usageUsed,
        file: file ?? this.file,
        mapping: mapping ?? this.mapping,
        classified: classified ?? this.classified,
        includeOverrides: includeOverrides ?? this.includeOverrides,
        selectedGroupId: clearSelectedGroup
            ? null
            : (selectedGroupId ?? this.selectedGroupId),
        parseError: clearParseError ? null : (parseError ?? this.parseError),
        parsing: parsing ?? this.parsing,
        templateBusy: templateBusy ?? this.templateBusy,
        templateError: templateError ?? this.templateError,
        importing: importing ?? this.importing,
        importError: importError ?? this.importError,
        result: result ?? this.result,
      );
}

class StudentImportViewModel extends Notifier<StudentImportViewState> {
  @override
  StudentImportViewState build() {
    Future.microtask(load);
    return const StudentImportViewState();
  }

  String? _teacherId;

  Future<void> load() async {
    state = state.copyWith(refsStatus: const UiState.loading());
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      _teacherId = teacherId;
      final students =
          await ref.read(studentsRepositoryProvider).list(teacherId);
      final groups = await ref.read(groupsRepositoryProvider).list(teacherId);
      // ملخص الاستخدام (§9-10): غيابه/فشله ⇒ بلا تحذير حد (لا قيم
      // مخترعة) — التحذير عرض فقط أصلًا.
      int? limit;
      var used = 0;
      try {
        final usage =
            await ref.read(planRepositoryProvider).usageSummary(teacherId);
        limit = usage?.students.limit;
        used = usage?.students.used ?? 0;
      } on AppError {
        limit = null;
      }
      state = state.copyWith(
        refsStatus: const UiState.data(true),
        existing: students
            .map((s) => ExistingStudentKey(
                  name: s.name,
                  publicCode: s.publicCode,
                  phone: s.phone,
                ),)
            .toList(),
        groups: groups,
        usageLimit: limit,
        clearUsageLimit: limit == null,
        usageUsed: used,
      );
      _reclassify();
    } on AppError catch (e) {
      state = state.copyWith(refsStatus: UiState.error(e));
    }
  }

  /// إعادة التصنيف من الملف + الخريطة الحالية (صف مثال القالب
  /// يُفرض خطأً دائمًا — لا يُستورد أبدًا إن رُفع كما هو).
  void _reclassify() {
    final file = state.file;
    if (file == null) return;
    final rows = rowsToStudents(file.rawRows, state.mapping);
    final base = classifyRows(rows, state.existing);
    state = state.copyWith(
      classified: base
          .map((c) => isTemplateExampleRow(c.row)
              ? ClassifiedRow(
                  row: c.row,
                  status: ImportRowStatus.error,
                  reason:
                      const ImportReason('students_import_example_row_reason'),
                  priceOverride: c.priceOverride,
                )
              : c,)
          .toList(),
    );
  }

  /// اختيار ملف وقراءته — الإلغاء يبقي الحالة كما هي بصمت.
  Future<void> pickFile() async {
    state = state.copyWith(parsing: true, clearParseError: true);
    try {
      final picked = await ref.read(importFilePickerProvider).pickImportFile();
      if (picked == null) {
        state = state.copyWith(parsing: false);
        return;
      }
      final parsed = parseStudentFileBytes(picked.name, picked.bytes);
      state = state.copyWith(
        parsing: false,
        file: parsed,
        mapping: autoMapHeaders(parsed.headers),
        includeOverrides: const {},
        step: StudentImportStep.preview,
      );
      _reclassify();
    } on ImportFileError catch (e) {
      state = state.copyWith(
        parsing: false,
        parseError: ImportReason(e.arbKey, e.args),
      );
    } catch (_) {
      state = state.copyWith(
        parsing: false,
        parseError: const ImportReason('students_import_parse_error_fallback'),
      );
    }
  }

  /// تنزيل قالب (xlsx/csv) عبر ورقة المشاركة — بديل تنزيل المتصفح.
  Future<void> downloadTemplate({required bool excel}) async {
    state = state.copyWith(templateBusy: true, templateError: false);
    try {
      final share = ref.read(importShareServiceProvider);
      final outcome = excel
          ? await share.shareBytesFile(
              filename: 'قالب-استيراد-الطلاب.xlsx',
              bytes: buildTemplateXlsx(),
              mimeType:
                  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            )
          : await share.shareBytesFile(
              filename: 'قالب-استيراد-الطلاب.csv',
              bytes: Uint8List.fromList(utf8.encode(buildTemplateCsv())),
              mimeType: 'text/csv',
            );
      state = state.copyWith(
        templateBusy: false,
        templateError: outcome == ImportShareOutcome.unavailable,
      );
    } catch (_) {
      state = state.copyWith(templateBusy: false, templateError: true);
    }
  }

  /// تغيير ربط عمود: حقل واحد لا يُربط بعمودين (مرآة الويب).
  void setMapping(int colIdx, ImportField? field) {
    final next = state.mapping
        .map((f) => f == field && field != null ? null : f)
        .toList();
    next[colIdx] = field;
    state = state.copyWith(mapping: next, includeOverrides: const {});
    _reclassify();
  }

  void setSelectedGroup(String? groupId) {
    state = state.copyWith(
      selectedGroupId: groupId,
      clearSelectedGroup: groupId == null,
    );
  }

  void setInclude(int rowNumber, bool included) {
    state = state.copyWith(
      includeOverrides: {...state.includeOverrides, rowNumber: included},
    );
  }

  void backToPick() {
    state = state.copyWith(step: StudentImportStep.pick, importError: false);
  }

  /// تنفيذ الحفظ عبر خدمة الاستيراد — النجاح ينقل لخطوة «تم»
  /// ويُبطل قائمة الطلاب حتى تعود محدّثة (مرآة إبطال الويب).
  Future<void> runImport({
    required String Function(String firstName) guardianNameFor,
  }) async {
    final teacherId = _teacherId;
    if (teacherId == null || state.importing) return;
    state = state.copyWith(importing: true, importError: false);
    try {
      final items = state.classified
          .map((c) => FileImportItem(
                classified: c,
                includeDuplicate: c.status == ImportRowStatus.duplicate &&
                    state.isIncluded(c),
              ),)
          .toList();
      final result =
          await ref.read(studentImportServiceProvider).importFromFile(
                teacherId,
                items,
                groupId: state.selectedGroupId,
                guardianNameFor: guardianNameFor,
              );
      state = state.copyWith(
        importing: false,
        result: result,
        step: StudentImportStep.done,
      );
      ref.invalidate(studentsListViewModelProvider);
    } catch (_) {
      state = state.copyWith(importing: false, importError: true);
    }
  }
}

final studentImportViewModelProvider =
    NotifierProvider<StudentImportViewModel, StudentImportViewState>(
  StudentImportViewModel.new,
);
