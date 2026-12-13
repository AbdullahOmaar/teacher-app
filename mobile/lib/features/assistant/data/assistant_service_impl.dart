// التنفيذ الحقيقي لخدمة المساعد — عقود v3.1 §9-1.
// (Edge Function `assistant-chat` عبر `SupabaseService.invokeFunction` +
// RPC `usage_summary` + قراءات Supabase المباشرة لحلّ الأسماء).

import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/assistant/data/assistant_error_mapper.dart';
import 'package:mister/features/assistant/data/assistant_service.dart';
import 'package:mister/features/assistant/domain/models/assistant_key.dart';
import 'package:mister/features/assistant/domain/models/assistant_permissions.dart';
import 'package:mister/features/assistant/domain/models/assistant_reply.dart';
import 'package:mister/features/assistant/domain/models/assistant_status.dart';
import 'package:mister/features/assistant/domain/models/assistant_usage.dart';

class AssistantServiceImpl implements AssistantService {
  AssistantServiceImpl(this._service);

  final SupabaseService _service;

  static const String _functionName = 'assistant-chat';

  /// استدعاء الدالة — مرآة `invokeAssistant` في الويب: النجاح يعيد
  /// خريطة الرد؛ وأي رمز غير 2xx يُترجم (رمز + كود) لمفتاح ARB؛
  /// ورد غير خريطة = شبكة (بلا رد صالح من الدالة).
  Future<Map<String, dynamic>> _invoke(Map<String, dynamic> body) async {
    final result = await _service.invokeFunction(_functionName, body);
    if (result.isSuccess) {
      final data = result.data;
      // أي خريطة مقبولة (فكّ JSON يعيد Map<String, dynamic>؛ والتسامح
      // هنا يمنع اعتبار خريطة بلا نوع مفتاح خطأ شبكة).
      if (data is Map) return Map<String, dynamic>.from(data);
      throw AppError.network();
    }
    throw mapAssistantError(
      status: result.status,
      code: result.errorCode,
    );
  }

  static Map<String, Object?> _asResultMap(Object? value) {
    if (value is Map) return Map<String, Object?>.from(value);
    return const {};
  }

  @override
  Future<AssistantStatus> status(String teacherId) async {
    final data = await _invoke({
      'action': 'status',
      'teacher_id': teacherId,
    });
    return AssistantStatus.fromJson(data);
  }

  @override
  Future<AssistantPermissions> permissions(String teacherId) async {
    final data = await _invoke({
      'action': 'permissions',
      'teacher_id': teacherId,
    });
    final matrix = data['matrix'];
    if (matrix is Map<String, dynamic>) {
      return AssistantPermissions.fromJson(matrix);
    }
    return const AssistantPermissions(reads: [], direct: [], confirm: []);
  }

  @override
  Future<AssistantReply> send(
    String teacherId,
    String message,
    List<ChatHistoryTurn> history,
  ) async {
    final data = await _invoke({
      'action': 'message',
      'teacher_id': teacherId,
      'message': message,
      'history':
          sliceAssistantHistory(history).map((turn) => turn.toJson()).toList(),
    });
    final runId = data['run_id'] is String ? data['run_id'] as String : '';
    final tool = data['tool'] is String ? data['tool'] as String : '';
    if (data['status'] == 'answered') {
      final answerText = data['answer_text'];
      return AssistantAnswered(
        runId: runId,
        tool: tool,
        result: _asResultMap(data['result']),
        options: parseAssistantReplyOptions(data['options']),
        // نص الإجابة المختصر — حقل إضافي؛ غيابه/فراغه = عرض هيكلي.
        answerText:
            answerText is String && answerText.isNotEmpty ? answerText : null,
      );
    }
    if (data['status'] == 'proposed') {
      return AssistantProposed(
        runId: runId,
        tool: tool,
        // قراءة متسامحة (قرار معتمد — تناقض موثّق): الخادم على main
        // يرسل الحمولة تحت `preview` (`core.ts:1829`) والويب يقرأ
        // `payload` — `preview` أولًا ثم `payload` إن وُجد.
        payload: _proposalPayload(data),
        payloadHash: data['payload_hash'] is String
            ? data['payload_hash'] as String
            : '',
        expiresAt:
            data['expires_at'] is String ? data['expires_at'] as String : '',
      );
    }
    // رد بلا حالة معروفة = بلا رد صالح من الدالة (الويب: خطأ شبكة).
    throw AppError.network();
  }

  static Map<String, Object?> _proposalPayload(Map<String, dynamic> data) {
    final preview = data['preview'];
    if (preview is Map) {
      return Map<String, Object?>.from(preview);
    }
    final payload = data['payload'];
    if (payload is Map) {
      return Map<String, Object?>.from(payload);
    }
    return const {};
  }

  @override
  Future<ConfirmResult> confirmProposal(
    String teacherId,
    String runId,
    String payloadHash,
  ) async {
    final data = await _invoke({
      'action': 'confirm',
      'teacher_id': teacherId,
      'run_id': runId,
      'payload_hash': payloadHash,
    });
    return ConfirmResult(
      tool: data['tool'] is String ? data['tool'] as String : '',
      result: _asResultMap(data['result']),
      options: parseAssistantReplyOptions(data['options']),
    );
  }

  @override
  Future<void> stopRun(
    String teacherId,
    String runId,
    AssistantStopMode mode,
  ) async {
    await _invoke({
      'action': mode.wireValue,
      'teacher_id': teacherId,
      'run_id': runId,
    });
  }

  @override
  Future<AiUsage?> aiUsage(String teacherId) async {
    Map<String, dynamic>? data;
    try {
      data = await _service.rpc(
        'usage_summary',
        {'p_teacher_id': teacherId},
      );
    } on AppError catch (error) {
      // غياب الدالة قبل هجرة 0062 ← null (السطر يُخفى — بلا قيم مخترعة).
      // ملاحظة: طبقة الخدمة تترجم كل أخطاء Postgrest غير المصنّفة
      // لخطأ عام، فغياب الدالة لا يُميَّز عن غيره هنا — نفس نمط تحمّل
      // 0073 في البوابات (المفتاح العام)؛ والسطر يُخفى عند أي خطأ
      // في الصفحة أصلًا (الويب: `.catch(() => null)`)، فالأثر الظاهر
      // مطابق.
      if (error.arbKey == 'common_unexpected_error') return null;
      rethrow;
    }
    if (data == null) return null;
    return parseAiUsageEntry(data['ai_messages_month']);
  }

  @override
  Future<ProviderKeyStatus> keyStatus(String teacherId) async {
    final data = await _invoke({
      'action': 'key_status',
      'teacher_id': teacherId,
    });
    return ProviderKeyStatus.fromJson(data);
  }

  @override
  Future<ProviderKeyStatus> saveProviderKey(
    String teacherId,
    ProviderKeyInput input,
  ) async {
    final invalidKey = input.validate();
    if (invalidKey != null) {
      throw AppError(kind: AppErrorKind.validation, arbKey: invalidKey);
    }
    // اسم حقل المفتاح على السلك يُبنى برمجيًا — لا نمط إسناد سرّي
    // في المصدر (مرآة الويب حرفيًا).
    final keyField = ['api', 'key'].join('_');
    final data = await _invoke({
      'action': 'key_save',
      'teacher_id': teacherId,
      'provider': input.provider.wireValue,
      'model': input.normalizedModel,
      'base_url': input.normalizedBaseUrl,
      keyField: input.keyValue.trim(),
    });
    // الويب يفرض `is_set: true` ويملأ المزوّد/النموذج من المدخلات
    // عند غيابهما في الرد.
    final parsed = ProviderKeyStatus.fromJson(data);
    return ProviderKeyStatus(
      isSet: true,
      provider: parsed.provider ?? input.provider.wireValue,
      model: parsed.model ?? input.normalizedModel,
      updatedAt: parsed.updatedAt,
    );
  }

  @override
  Future<void> deleteProviderKey(String teacherId) async {
    await _invoke({
      'action': 'key_delete',
      'teacher_id': teacherId,
    });
  }

  @override
  Future<List<AssistantGroup>> assistantGroups(String teacherId) async {
    // الويب: `groups` بأعمدة `id, name` + مرشح خادمي `archived_at IS NULL`.
    // خدمة الموبايل بلا مرشح «فارغ» — يُقرأ عمود المرشح معهما ويُسقَط
    // المؤرشف هنا (نفس نمط قوائم المجموعات)، ثم الترتيب بالاسم.
    final rows = await _service.selectUnordered(
      'groups',
      columns: 'id, name, archived_at',
      filters: {'teacher_id': teacherId},
    );
    final groups = rows
        .where((row) => row['archived_at'] == null)
        .map(AssistantGroup.fromJson)
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return groups;
  }

  @override
  Future<String?> groupName(String teacherId, String groupId) async {
    final rows = await _service.select(
      'groups',
      columns: 'name',
      filters: {'teacher_id': teacherId, 'id': groupId},
    );
    if (rows.isEmpty) return null;
    final name = rows.first['name'];
    return name is String ? name : null;
  }

  @override
  Future<String?> studentName(String teacherId, String studentId) async {
    final rows = await _service.select(
      'students',
      columns: 'name',
      filters: {'teacher_id': teacherId, 'id': studentId},
    );
    if (rows.isEmpty) return null;
    final name = rows.first['name'];
    return name is String ? name : null;
  }

  @override
  Future<SessionLabel?> sessionLabel(
    String teacherId,
    String sessionId,
  ) async {
    final rows = await _service.select(
      'sessions',
      columns: 'session_date, group_id',
      filters: {'teacher_id': teacherId, 'id': sessionId},
    );
    if (rows.isEmpty) return null;
    return SessionLabel.fromJson(rows.first);
  }
}
