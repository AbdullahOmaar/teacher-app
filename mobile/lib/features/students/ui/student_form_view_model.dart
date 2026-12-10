import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/students/domain/models/bulk_import.dart';
import 'package:mister/features/students/domain/models/student.dart';

/// اختيار مجموعة واحد في نموذج الطالب (مفعّل + سعر خاص + حصص مسبقة).
class StudentGroupSelection {
  const StudentGroupSelection({
    required this.groupId,
    required this.checked,
    this.priceOverride,
    this.prepaidSessions,
  });

  final String groupId;
  final bool checked;
  final double? priceOverride;
  final int? prepaidSessions;
}

class StudentFormState {
  const StudentFormState({
    this.groups = const [],
    this.initialEnrollments = const [],
    this.loaded = false,
    this.formError,
    this.submitting = false,
    this.done = false,
    this.phoneClashName,
  });

  final List<Group> groups;
  final List<Enrollment> initialEnrollments;
  final bool loaded;

  /// خطأ الإرسال — الـView تترجمه بمفتاحه ووسائطه، لا نص خام.
  final AppError? formError;
  final bool submitting;
  final bool done;

  /// اسم الطالب صاحب الرقم المكرر — تحذير تأكيد لا منع (MR-D124).
  final String? phoneClashName;

  StudentFormState copyWith({
    List<Group>? groups,
    List<Enrollment>? initialEnrollments,
    bool? loaded,
    AppError? formError,
    bool clearFormError = false,
    bool? submitting,
    bool? done,
    String? phoneClashName,
    bool clearPhoneClash = false,
  }) {
    return StudentFormState(
      groups: groups ?? this.groups,
      initialEnrollments: initialEnrollments ?? this.initialEnrollments,
      loaded: loaded ?? this.loaded,
      formError: clearFormError ? null : (formError ?? this.formError),
      submitting: submitting ?? this.submitting,
      done: done ?? this.done,
      phoneClashName:
          clearPhoneClash ? null : (phoneClashName ?? this.phoneClashName),
    );
  }
}

/// فيوموديل نموذج الطالب — المعرّف '' = إنشاء، وغيره = تعديل.
/// الإنشاء ذرّي عبر `createStudentWithEnrollments` (0082) فلا طالب
/// يتيم، والتعديل حماية تفاؤلية ثم مزامنة تسجيلات (مرآة الويب).
class StudentFormViewModel extends FamilyNotifier<StudentFormState, String> {
  bool _inFlight = false;
  String _confirmedClashKey = '';
  StudentInput? _pendingInput;
  List<StudentGroupSelection> _pendingSelections = const [];
  DateTime? _pendingExpectedUpdatedAt;

  @override
  StudentFormState build(String studentId) {
    Future.microtask(_load);
    return const StudentFormState();
  }

  bool get isEdit => arg.isNotEmpty;

  Future<void> _load() async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final groups = await ref.read(groupsRepositoryProvider).list(teacherId);
      final initial = isEdit
          ? await ref
              .read(studentsRepositoryProvider)
              .listStudentEnrollments(teacherId, arg)
          : const <Enrollment>[];
      state = state.copyWith(
        groups: groups,
        initialEnrollments: initial,
        loaded: true,
      );
    } catch (_) {
      state = state.copyWith(loaded: true);
    }
  }

  Future<void> confirmPhoneClash() async {
    final input = _pendingInput;
    if (input == null) return;
    _confirmedClashKey = '${input.phone ?? ''}|${input.guardianPhone ?? ''}';
    state = state.copyWith(clearPhoneClash: true);
    await submit(
      input,
      selections: _pendingSelections,
      expectedUpdatedAt: _pendingExpectedUpdatedAt,
    );
  }

  void dismissPhoneClash() => state = state.copyWith(clearPhoneClash: true);

  Future<void> submit(
    StudentInput input, {
    required List<StudentGroupSelection> selections,
    DateTime? expectedUpdatedAt,
  }) async {
    if (_inFlight) return;
    state = state.copyWith(clearFormError: true, clearPhoneClash: true);
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final repo = ref.read(studentsRepositoryProvider);

      // تحذير الرقم المكرر قبل أي كتابة — التأكيد مربوط بالرقمين.
      final clashKey = '${input.phone ?? ''}|${input.guardianPhone ?? ''}';
      if (_confirmedClashKey != clashKey) {
        final clash = await repo.findPhoneClash(
          teacherId,
          input,
          excludeStudentId: isEdit ? arg : null,
        );
        if (clash != null) {
          _pendingInput = input;
          _pendingSelections = selections;
          _pendingExpectedUpdatedAt = expectedUpdatedAt;
          state = state.copyWith(phoneClashName: clash.name);
          return;
        }
      }

      _inFlight = true;
      state = state.copyWith(submitting: true);
      final checked = selections.where((s) => s.checked).toList();
      if (isEdit) {
        await repo.update(
          teacherId,
          arg,
          input,
          expectedUpdatedAt: expectedUpdatedAt,
        );
        final existingByGroup = {
          for (final e in state.initialEnrollments) e.groupId: e,
        };
        for (final sel in selections) {
          final existing = existingByGroup[sel.groupId];
          if (sel.checked) {
            await repo.enroll(
              teacherId,
              EnrollmentInput(
                studentId: arg,
                groupId: sel.groupId,
                priceOverride: sel.priceOverride,
                prepaidSessions: sel.prepaidSessions,
              ),
            );
          } else if (existing != null) {
            await repo.deleteEnrollment(teacherId, existing.id);
          }
        }
      } else {
        await repo.createStudentWithEnrollments(
          teacherId,
          BulkStudentInput(
            name: input.name,
            grade: input.grade,
            school: input.school,
            phone: input.phone,
            guardianName: input.guardianName,
            guardianPhone: input.guardianPhone,
            levelNote: input.levelNote,
            paused: input.paused,
          ),
          [
            for (final sel in checked)
              AtomicEnrollmentInput(
                groupId: sel.groupId,
                priceOverride: sel.priceOverride,
                prepaidSessions: sel.prepaidSessions,
              ),
          ],
        );
      }
      state = state.copyWith(submitting: false, done: true);
    } on AppError catch (e) {
      state = state.copyWith(submitting: false, formError: e);
    } catch (_) {
      state = state.copyWith(
        submitting: false,
        formError: AppError.unknown(),
      );
    } finally {
      _inFlight = false;
    }
  }
}

final studentFormViewModelProvider =
    NotifierProvider.family<StudentFormViewModel, StudentFormState, String>(
  StudentFormViewModel.new,
);
