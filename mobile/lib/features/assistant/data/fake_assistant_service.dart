import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/assistant/data/assistant_service.dart';
import 'package:mister/features/assistant/domain/models/assistant_key.dart';
import 'package:mister/features/assistant/domain/models/assistant_permissions.dart';
import 'package:mister/features/assistant/domain/models/assistant_reply.dart';
import 'package:mister/features/assistant/domain/models/assistant_status.dart';
import 'package:mister/features/assistant/domain/models/assistant_usage.dart';

// تنفيذ وهمي لـ AssistantService — لوضع تطوير الواجهة واختباراتها فقط.
//
// ردود حتمية ثابتة (fixtures) مطابقة لأشكال العقود — بلا أرقام مخترعة:
// الرد الافتراضي إجابة نصية ثابتة، والاقتراح الافتراضي إضافة طالب
// لمجموعة ثابتة. المساعد «مطفأ» فقط عند ضبط `disabled` صراحةً —
// وعندها `send` يرفض صراحةً بدل محاكاة إجابة (قاعدة F2-T3).
class FakeAssistantService implements AssistantService {
  FakeAssistantService({
    this.disabled = false,
    AssistantStatus? status,
    AssistantReply? reply,
    ProviderKeyStatus? keyStatus,
    this.aiUsageFixture,
    List<AssistantGroup>? groups,
    this.confirmResultFixture,
  })  : statusFixture = status ??
            const AssistantStatus(
              enabled: true,
              hasKey: false,
              provider: null,
              keySource: null,
              needsKey: false,
              plannerMode: AssistantPlannerMode.deterministic,
            ),
        replyFixture = reply ??
            const AssistantAnswered(
              runId: 'run-fixture',
              tool: 'assistant_answer',
              result: {'text': 'رد تجريبي ثابت'},
            ),
        keyStatusFixture = keyStatus ??
            const ProviderKeyStatus(
              isSet: false,
              provider: null,
              model: null,
              updatedAt: null,
            ),
        groupsFixture = groups ??
            const [
              AssistantGroup(id: 'g1', name: 'مجموعة أ'),
              AssistantGroup(id: 'g2', name: 'مجموعة ب'),
            ];

  /// المساعد مطفأ في هذا الـFake — `send` يرفض صراحةً.
  final bool disabled;

  /// الحالة الثابتة (افتراضيًا: مفعّل + وضع حتمي بلا مفتاح — جاهز).
  final AssistantStatus statusFixture;

  /// الرد الثابت الذي يعيده `send`.
  final AssistantReply replyFixture;

  /// حالة المفتاح المخزّنة (تتغير مع `saveProviderKey`/`deleteProviderKey`).
  ProviderKeyStatus keyStatusFixture;

  /// استخدام الذكاء الثابت (افتراضيًا null = بلا بيانات فيُخفى السطر).
  final AiUsage? aiUsageFixture;

  /// مجموعات السنتر الثابتة.
  final List<AssistantGroup> groupsFixture;

  /// نتيجة تأكيد ثابتة (null = الافتراضية إضافة طالب).
  final ConfirmResult? confirmResultFixture;

  /// آخر رسالة أُرسلت (لفحص الاختبارات) + سجلها.
  String? lastMessage;
  List<ChatHistoryTurn> lastHistory = const [];

  @override
  Future<AssistantStatus> status(String teacherId) async => statusFixture;

  @override
  Future<AssistantPermissions> permissions(String teacherId) async {
    return const AssistantPermissions(reads: [], direct: [], confirm: []);
  }

  @override
  Future<AssistantReply> send(
    String teacherId,
    String message,
    List<ChatHistoryTurn> history,
  ) async {
    if (disabled) {
      throw UnsupportedError(
        'المساعد مطفأ حاليًا — التفعيل قرار مالك (عقود v2.0 §8-3)',
      );
    }
    lastMessage = message;
    lastHistory = sliceAssistantHistory(history);
    return replyFixture;
  }

  @override
  Future<ConfirmResult> confirmProposal(
    String teacherId,
    String runId,
    String payloadHash,
  ) async {
    return confirmResultFixture ??
        const ConfirmResult(
          tool: 'add_student',
          result: {'student_id': 'student-fixture'},
        );
  }

  @override
  Future<void> stopRun(
    String teacherId,
    String runId,
    AssistantStopMode mode,
  ) async {}

  @override
  Future<AiUsage?> aiUsage(String teacherId) async => aiUsageFixture;

  @override
  Future<ProviderKeyStatus> keyStatus(String teacherId) async =>
      keyStatusFixture;

  @override
  Future<ProviderKeyStatus> saveProviderKey(
    String teacherId,
    ProviderKeyInput input,
  ) async {
    final invalidKey = input.validate();
    if (invalidKey != null) {
      throw AppError(kind: AppErrorKind.validation, arbKey: invalidKey);
    }
    keyStatusFixture = ProviderKeyStatus(
      isSet: true,
      provider: input.provider.wireValue,
      model: input.normalizedModel,
      updatedAt: '2026-11-29T00:00:00Z',
    );
    return keyStatusFixture;
  }

  @override
  Future<void> deleteProviderKey(String teacherId) async {
    keyStatusFixture = const ProviderKeyStatus(
      isSet: false,
      provider: null,
      model: null,
      updatedAt: null,
    );
  }

  @override
  Future<List<AssistantGroup>> assistantGroups(String teacherId) async =>
      List.of(groupsFixture);

  @override
  Future<String?> groupName(String teacherId, String groupId) async {
    for (final group in groupsFixture) {
      if (group.id == groupId) return group.name;
    }
    return null;
  }

  @override
  Future<String?> studentName(String teacherId, String studentId) async {
    if (studentId == 's1') return 'طالب ثابت';
    return null;
  }

  @override
  Future<SessionLabel?> sessionLabel(
    String teacherId,
    String sessionId,
  ) async {
    if (sessionId == 'sess1') {
      return const SessionLabel(date: '2026-11-29', groupId: 'g1');
    }
    return null;
  }
}
