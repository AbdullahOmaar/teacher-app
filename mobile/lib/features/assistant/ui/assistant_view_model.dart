import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/assistant/data/assistant_service.dart';
import 'package:mister/features/assistant/domain/models/assistant_chat.dart';
import 'package:mister/features/assistant/domain/models/assistant_key.dart';
import 'package:mister/features/assistant/domain/models/assistant_permissions.dart';
import 'package:mister/features/assistant/domain/models/assistant_reply.dart';
import 'package:mister/features/assistant/domain/models/assistant_status.dart';
import 'package:mister/features/assistant/domain/models/assistant_usage.dart';

/// نوع منتقي المجموعة المفتوح في الإجراءات السريعة — مرآة
/// `GroupPickerKind` في `AssistantQuickActions.tsx`.
enum QuickPickerKind { homework, sessions, generate }

class AssistantChatState {
  const AssistantChatState({
    this.status = const UiState.loading(),
    this.permissions,
    this.aiUsage,
    this.messages = const [],
    this.busy = false,
    this.confirmingId,
    this.pickerKind,
    this.groups = const [],
    this.groupsLoading = false,
    this.prefill,
    this.prefillNonce = 0,
  });

  /// حالة المساعد (تحميل/بيانات/خطأ — الخطأ يُترجم لبطاقة حالة).
  final UiState<AssistantStatus> status;

  /// مصفوفة الصلاحيات المعلنة (null = لم تُقرأ بعد أو فشلت —
  /// القسم يُخفى حينها، بلا خطأ خام).
  final AssistantPermissions? permissions;

  /// استخدام رسائل الشهر (null = بلا بيانات قبل 0062 — السطر يُخفى).
  final AiUsage? aiUsage;

  final List<ChatMessage> messages;
  final bool busy;

  /// معرّف الاقتراح الجاري تأكيده (واحد في المرة — مرآة الويب).
  final int? confirmingId;

  /// منتقي المجموعة المفتوح (null = مغلق).
  final QuickPickerKind? pickerKind;
  final List<AssistantGroup> groups;
  final bool groupsLoading;

  /// نص تعبئة مسبقة لصندوق الكتابة + عدّاد يميّز كل طلب (الـView
  /// تستمع للعدّاد وتضع النص في المتحكم).
  final String? prefill;
  final int prefillNonce;

  AssistantStatus? get statusValue {
    return switch (status) {
      UiData(value: final s) => s,
      _ => null,
    };
  }

  bool get chatReady => statusValue?.chatReady ?? false;

  AssistantChatState copyWith({
    UiState<AssistantStatus>? status,
    AssistantPermissions? permissions,
    AiUsage? aiUsage,
    List<ChatMessage>? messages,
    bool? busy,
    int? confirmingId,
    bool clearConfirmingId = false,
    QuickPickerKind? pickerKind,
    bool clearPickerKind = false,
    List<AssistantGroup>? groups,
    bool? groupsLoading,
    String? prefill,
    int? prefillNonce,
  }) =>
      AssistantChatState(
        status: status ?? this.status,
        permissions: permissions ?? this.permissions,
        aiUsage: aiUsage ?? this.aiUsage,
        messages: messages ?? this.messages,
        busy: busy ?? this.busy,
        confirmingId:
            clearConfirmingId ? null : (confirmingId ?? this.confirmingId),
        pickerKind: clearPickerKind ? null : (pickerKind ?? this.pickerKind),
        groups: groups ?? this.groups,
        groupsLoading: groupsLoading ?? this.groupsLoading,
        prefill: prefill ?? this.prefill,
        prefillNonce: prefillNonce ?? this.prefillNonce,
      );
}

/// فيوموديل شات المساعد (F3-T2 — عقود v3.1 §9-1).
///
/// التدفق مرآة `AssistantPage.tsx` حرفيًا: دفع رسالة المستخدم ←
/// `busy` ← الرد (نص/قراءة/اقتراح)؛ السجل المرسل يُبنى **بعد**
/// دفع رسالة المستخدم فيشملها كآخر دور، آخر 10 أدوار؛ الإيقاف
/// يضبط علمًا فقط والتدفق يوقف الاقتراح الواصل خادميًا؛ التأكيد
/// يُبطل المستودعات المتأثرة؛ البطاقة تُقفل محليًا على أي حال.
class AssistantChatViewModel extends Notifier<AssistantChatState> {
  int _nextId = 1;
  bool _stopRequested = false;

  @override
  AssistantChatState build() {
    Future.microtask(load);
    return const AssistantChatState();
  }

  AssistantService get _service => ref.read(assistantServiceProvider);

  Future<String> _teacherId() => ref.read(currentTeacherIdProvider.future);

  Future<void> load() async {
    state = state.copyWith(status: const UiState.loading());
    try {
      final teacherId = await _teacherId();
      final status = await _service.status(teacherId);
      state = state.copyWith(status: UiState.data(status));
      // المصفوفة والاستخدام معلومتان ثانويتان — فشلهما لا يكسر الشات.
      try {
        final permissions = await _service.permissions(teacherId);
        state = state.copyWith(permissions: permissions);
      } catch (_) {
        // تبقى null فيُخفى قسم المصفوفة.
      }
      try {
        final usage = await _service.aiUsage(teacherId);
        if (usage != null) state = state.copyWith(aiUsage: usage);
      } catch (_) {
        // تبقى null فيُخفى سطر الاستخدام.
      }
    } on AppError catch (e) {
      state = state.copyWith(status: UiState.error(e));
    } catch (_) {
      state = state.copyWith(status: UiState.error(AppError.unknown()));
    }
  }

  Future<void> retryLoad() => load();

  List<ChatMessage> _withMessage(ChatMessage message) {
    return [...state.messages, message];
  }

  List<ChatMessage> _replaceProposal(
    int id,
    ProposalState next,
  ) {
    return [
      for (final m in state.messages)
        if (m is ChatProposalMessage && m.id == id)
          m.copyWithState(next)
        else
          m,
    ];
  }

  /// سجل المحادثة المرسل للدالة: أدوار المستخدم + نصوص المساعد
  /// الحقيقية فقط، آخر 10 — يُبنى بعد دفع رسالة المستخدم الجديدة
  /// فتشملها كآخر دور (مرآة `buildHistory` في الويب حرفيًا).
  List<ChatHistoryTurn> _buildHistory(List<ChatMessage> messages) {
    final turns = <ChatHistoryTurn>[];
    for (final m in messages) {
      if (m is ChatUserMessage) {
        turns.add(ChatHistoryTurn(role: 'user', text: m.text));
      } else if (m is ChatTextMessage && m.text != null) {
        turns.add(ChatHistoryTurn(role: 'assistant', text: m.text!));
      }
    }
    return sliceAssistantHistory(turns);
  }

  Future<void> send(String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty || state.busy || !state.chatReady) return;
    final userMessage = ChatUserMessage(id: _nextId++, text: text);
    final messages = _withMessage(userMessage);
    state = state.copyWith(messages: messages, busy: true);
    _stopRequested = false;
    try {
      final teacherId = await _teacherId();
      final history = _buildHistory(messages);
      final reply = await _service.send(teacherId, text, history);
      if (_stopRequested) {
        // الإيقاف أثناء التشغيل: الاقتراح الواصل يُوقَف خادميًا
        // ولا يُعرض — ورسالة «أُوقف» فقط (مرآة الويب).
        try {
          await _service.stopRun(
            teacherId,
            reply.runId,
            AssistantStopMode.stop,
          );
        } catch (_) {
          // البطاقة لا تظهر على أي حال.
        }
        state = state.copyWith(
          messages: _withMessage(
            ChatTextMessage(
              id: _nextId++,
              textKey: 'assistant_stopped_msg',
            ),
          ),
        );
        return;
      }
      if (reply is AssistantAnswered) {
        if (reply.tool == 'assistant_answer') {
          state = state.copyWith(
            messages: _withMessage(
              ChatTextMessage(
                id: _nextId++,
                text: readStr(reply.result['text']),
                options: reply.options,
              ),
            ),
          );
        } else {
          state = state.copyWith(
            messages: _withMessage(
              ChatReadMessage(
                id: _nextId++,
                tool: reply.tool,
                result: reply.result,
                answerText: reply.answerText,
                options: reply.options,
              ),
            ),
          );
        }
        return;
      }
      if (reply is AssistantProposed) {
        final resolved = await _resolveProposal(teacherId, reply);
        state = state.copyWith(messages: _withMessage(resolved));
      }
    } on AppError catch (e) {
      // فشل الشبكة يُعرض بنص المساعد الخاص لا العام (مفتاح
      // `assistant_err_network` — الويب `errNetwork`).
      final key = e.arbKey == 'common_network_error'
          ? 'assistant_err_network'
          : e.arbKey;
      state = state.copyWith(
        messages: _withMessage(
          ChatErrorMessage(id: _nextId++, errorKey: key),
        ),
      );
    } catch (_) {
      state = state.copyWith(
        messages: _withMessage(
          ChatErrorMessage(
            id: _nextId++,
            errorKey: 'common_unexpected_error',
          ),
        ),
      );
    } finally {
      state = state.copyWith(busy: false);
    }
  }

  /// زر الإيقاف أثناء التشغيل يضبط علمًا فقط (مرآة الويب).
  void stopSending() {
    _stopRequested = true;
  }

  /// حلّ معاينة الاقتراح حرفيًا (`resolveProposal` في الويب) —
  /// أسماء المجموعة/الطالب/الحصة من قراءات الخدمة؛ والقراءة
  /// المتسامحة (`preview` أولًا) في طبقة الخدمة نفسها تجعل
  /// الحمولة شغالة فعلًا على الموبايل (قرار v3.1).
  Future<ChatProposalMessage> _resolveProposal(
    String teacherId,
    AssistantProposed reply,
  ) async {
    final p = reply.payload;
    final id = _nextId++;
    if (reply.tool == 'add_student') {
      final groupName = await _service.groupName(
        teacherId,
        readStr(p['group_id']),
      );
      final lines = <ProposalLine>[
        // (D140) مطابقة مش حرفية تُعرض كاستبدال صريح قبل التأكيد.
        if (readStr(p['group_recovered_from']).isNotEmpty)
          ProposalLine(
            labelKey: 'assistant_field_group',
            valueKey: 'assistant_group_recovered_line',
            valueParams: {
              'written': readStr(p['group_recovered_from']),
              'resolved': groupName ?? readStr(p['group_id']),
            },
          ),
        ProposalLine(
          labelKey: 'assistant_field_name',
          value: readStr(p['name']),
        ),
        ProposalLine(
          labelKey: 'assistant_field_group',
          value: groupName ?? readStr(p['group_id']),
        ),
      ];
      if (readStr(p['phone']).isNotEmpty) {
        lines.add(
          ProposalLine(
            labelKey: 'assistant_field_phone',
            value: readStr(p['phone']),
          ),
        );
      }
      if (readStr(p['grade']).isNotEmpty) {
        lines.add(
          ProposalLine(
            labelKey: 'assistant_field_grade',
            value: readStr(p['grade']),
          ),
        );
      }
      return ChatProposalMessage(
        id: id,
        tool: reply.tool,
        runId: reply.runId,
        payloadHash: reply.payloadHash,
        expiresAt: DateTime.tryParse(reply.expiresAt),
        titleKey: 'assistant_proposal_add_student',
        lines: lines,
      );
    }
    if (reply.tool == 'set_homework') {
      final results = await Future.wait([
        _service.studentName(teacherId, readStr(p['student_id'])),
        _service.sessionLabel(teacherId, readStr(p['session_id'])),
      ]);
      final studentName = results[0] as String?;
      final session = results[1] as SessionLabel?;
      return ChatProposalMessage(
        id: id,
        tool: reply.tool,
        runId: reply.runId,
        payloadHash: reply.payloadHash,
        expiresAt: DateTime.tryParse(reply.expiresAt),
        titleKey: p['done'] == true
            ? 'assistant_proposal_set_homework_done'
            : 'assistant_proposal_set_homework_missing',
        lines: [
          ProposalLine(
            labelKey: 'assistant_field_student',
            value: studentName ?? readStr(p['student_id']),
          ),
          ProposalLine(
            labelKey: 'assistant_field_session',
            value: session?.date ?? readStr(p['session_id']),
          ),
        ],
      );
    }
    if (reply.tool == 'generate_sessions') {
      final groupName = await _service.groupName(
        teacherId,
        readStr(p['group_id']),
      );
      return ChatProposalMessage(
        id: id,
        tool: reply.tool,
        runId: reply.runId,
        payloadHash: reply.payloadHash,
        expiresAt: DateTime.tryParse(reply.expiresAt),
        titleKey: 'assistant_proposal_generate_sessions',
        titleMonth: readStr(p['month']),
        lines: [
          ProposalLine(
            labelKey: 'assistant_field_group',
            value: groupName ?? readStr(p['group_id']),
          ),
          ProposalLine(
            labelKey: 'assistant_field_month',
            value: readStr(p['month']),
          ),
        ],
      );
    }
    if (reply.tool == 'batch_actions') {
      // إجراء مجمّع: سطر لكل خطوة بترتيب التنفيذ بأسماء محلولة،
      // وسطر تصريح لكل خطوة مُتخطّاة عند التخطيط بسببها.
      final lines = <ProposalLine>[];
      for (final step in readRecords(p['steps'])) {
        final sp = step['payload'];
        if (sp is! Map) continue;
        final payload = Map<String, Object?>.from(sp);
        switch (readStr(step['tool'])) {
          case 'add_student':
            final groupName = await _service.groupName(
              teacherId,
              readStr(payload['group_id']),
            );
            lines.add(
              ProposalLine(
                labelKey: 'assistant_proposal_add_student',
                value:
                    '${readStr(payload['name'])} — ${groupName ?? readStr(payload['group_id'])}',
              ),
            );
          case 'generate_sessions':
            final groupName = await _service.groupName(
              teacherId,
              readStr(payload['group_id']),
            );
            lines.add(
              ProposalLine(
                labelKey: 'assistant_proposal_generate_sessions',
                labelParams: {'month': readStr(payload['month'])},
                value: groupName ?? readStr(payload['group_id']),
              ),
            );
          case 'set_homework':
            final studentName = await _service.studentName(
              teacherId,
              readStr(payload['student_id']),
            );
            lines.add(
              ProposalLine(
                labelKey: payload['done'] == true
                    ? 'assistant_proposal_set_homework_done'
                    : 'assistant_proposal_set_homework_missing',
                value: studentName ?? readStr(payload['student_id']),
              ),
            );
        }
      }
      for (final skipped in readRecords(p['skipped'])) {
        lines.add(
          ProposalLine(
            labelKey: 'assistant_batch_skipped_label',
            valueKey: 'assistant_batch_skipped_value',
            valueParams: {
              'tool': readStr(skipped['tool']),
              'reason': readStr(skipped['reason']),
            },
          ),
        );
      }
      return ChatProposalMessage(
        id: id,
        tool: reply.tool,
        runId: reply.runId,
        payloadHash: reply.payloadHash,
        expiresAt: DateTime.tryParse(reply.expiresAt),
        titleKey: 'assistant_proposal_batch',
        lines: lines,
      );
    }
    if (reply.tool == 'create_alert_rule') {
      return ChatProposalMessage(
        id: id,
        tool: reply.tool,
        runId: reply.runId,
        payloadHash: reply.payloadHash,
        expiresAt: DateTime.tryParse(reply.expiresAt),
        titleKey: 'assistant_proposal_alert_rule',
        lines: [
          ProposalLine(
            labelKey: 'assistant_field_condition',
            valueKey: 'assistant_alert_condition_absence',
            valueParams: {'count': readNum(p['min_absences']).toInt()},
          ),
        ],
      );
    }
    if (reply.tool == 'delete_alert_rule') {
      final min = readNum(p['min_absences']).toInt();
      return ChatProposalMessage(
        id: id,
        tool: reply.tool,
        runId: reply.runId,
        payloadHash: reply.payloadHash,
        expiresAt: DateTime.tryParse(reply.expiresAt),
        titleKey: 'assistant_proposal_delete_alert_rule',
        lines: [
          ProposalLine(
            labelKey: 'assistant_field_condition',
            valueKey: min == 0
                ? 'assistant_alert_delete_all'
                : 'assistant_alert_condition_absence',
            valueParams: min == 0 ? const {} : {'count': min},
          ),
        ],
      );
    }
    if (reply.tool == 'create_reminder') {
      return ChatProposalMessage(
        id: id,
        tool: reply.tool,
        runId: reply.runId,
        payloadHash: reply.payloadHash,
        expiresAt: DateTime.tryParse(reply.expiresAt),
        titleKey: 'assistant_proposal_reminder',
        lines: [
          ProposalLine(
            labelKey: 'assistant_field_note',
            value: readStr(p['note']),
          ),
          ProposalLine(
            labelKey: 'assistant_field_due_date',
            value: readStr(p['due_date']),
          ),
        ],
      );
    }
    if (reply.tool == 'memory_remember') {
      return ChatProposalMessage(
        id: id,
        tool: reply.tool,
        runId: reply.runId,
        payloadHash: reply.payloadHash,
        expiresAt: DateTime.tryParse(reply.expiresAt),
        titleKey: 'assistant_proposal_mem_remember',
        lines: [
          ProposalLine(
            labelKey: 'assistant_field_mem_key',
            value: readStr(p['mem_key']),
          ),
          ProposalLine(
            labelKey: 'assistant_field_mem_value',
            value: readStr(p['mem_value']),
          ),
        ],
      );
    }
    if (reply.tool == 'memory_forget') {
      final memKey = readStr(p['mem_key']);
      return ChatProposalMessage(
        id: id,
        tool: reply.tool,
        runId: reply.runId,
        payloadHash: reply.payloadHash,
        expiresAt: DateTime.tryParse(reply.expiresAt),
        titleKey: 'assistant_proposal_mem_forget',
        lines: [
          ProposalLine(
            labelKey: 'assistant_field_mem_key',
            value: memKey,
            valueKey: memKey.isEmpty ? 'assistant_mem_forget_all' : null,
          ),
        ],
      );
    }
    // أداة غير معروفة: اسم الأداة عنوانًا + مدخلات الحمولة بأسطر
    // مصممة (قيم مركّبة تُفكّك نصيًا — لا حمولة خام مشوّهة).
    return ChatProposalMessage(
      id: id,
      tool: reply.tool,
      runId: reply.runId,
      payloadHash: reply.payloadHash,
      expiresAt: DateTime.tryParse(reply.expiresAt),
      lines: [
        for (final entry in p.entries)
          ProposalLine(
            labelRaw: entry.key,
            value: genericValueText(entry.value, '، '),
          ),
      ],
    );
  }

  Future<void> confirmProposal(ChatProposalMessage message) async {
    if (state.confirmingId != null || message.state != ProposalState.pending) {
      return;
    }
    state = state.copyWith(confirmingId: message.id);
    try {
      final teacherId = await _teacherId();
      final result = await _service.confirmProposal(
        teacherId,
        message.runId,
        message.payloadHash,
      );
      state = state.copyWith(
        messages: _replaceProposal(message.id, ProposalState.executed),
      );
      // إبطال المستودعات المتأثرة — مرآة `invalidatePrefixes` في الويب.
      switch (message.tool) {
        case 'add_student':
          ref.invalidate(studentsRepositoryProvider);
          ref.invalidate(groupsRepositoryProvider);
        case 'set_homework':
          ref.invalidate(attendanceRepositoryProvider);
        case 'generate_sessions':
          ref.invalidate(scheduleRepositoryProvider);
        case 'batch_actions':
          // الحزمة قد تلمس أي مجال — إبطال شامل للمستودعات الأربعة.
          ref.invalidate(studentsRepositoryProvider);
          ref.invalidate(groupsRepositoryProvider);
          ref.invalidate(scheduleRepositoryProvider);
          ref.invalidate(attendanceRepositoryProvider);
      }
      // لا فقاعة «اتنفذ بنجاح» منفصلة: البطاقة تنكمش لسطر الحالة
      // بنفس النص (مرآة الويب). الاستثناءات تحمل معلومة زائدة:
      // توليد الحصص (العدد)، حفظ الذاكرة (البند + خيارات ما بعد
      // التنفيذ)، وتنفيذ الحزمة الجزئي (ما تُخطّي ولماذا).
      if (message.tool == 'memory_remember') {
        state = state.copyWith(
          messages: _withMessage(
            ChatTextMessage(
              id: _nextId++,
              textKey: 'assistant_mem_saved_msg',
              params: {'value': readStr(result.result['mem_value'])},
              options: result.options,
            ),
          ),
        );
      } else if (message.tool == 'generate_sessions') {
        state = state.copyWith(
          messages: _withMessage(
            ChatTextMessage(
              id: _nextId++,
              textKey: 'assistant_executed_created',
              params: {'count': readNum(result.result['created']).toInt()},
            ),
          ),
        );
      } else if (message.tool == 'batch_actions') {
        final skippedSteps = readRecords(result.result['skipped']);
        if (skippedSteps.isNotEmpty) {
          state = state.copyWith(
            messages: _withMessage(
              ChatTextMessage(
                id: _nextId++,
                textKey: 'assistant_batch_partial_msg',
                params: {
                  'done': readRecords(result.result['steps']).length,
                  'skipped': skippedSteps.length,
                  // سطر لكل مُتخطّى: «toolId\tالسبب» — الـView يترجم
                  // اسم الأداة المعروفة ويعرض السبب كما رجع.
                  'detail': skippedSteps
                      .map(
                        (s) => '${readStr(s['tool'])}\t${readStr(s['reason'])}',
                      )
                      .join('\n'),
                },
              ),
            ),
          );
        }
      }
    } on AppError catch (e) {
      // 409 ← نص التعارض؛ وإلا رسالة الفشل العامة للاقتراح.
      final key = e.arbKey == 'assistant_err_conflict'
          ? 'assistant_err_conflict'
          : 'assistant_failed_msg';
      state = state.copyWith(
        messages: [
          ..._replaceProposal(message.id, ProposalState.failed),
          ChatErrorMessage(id: _nextId++, errorKey: key),
        ],
      );
    } catch (_) {
      state = state.copyWith(
        messages: [
          ..._replaceProposal(message.id, ProposalState.failed),
          ChatErrorMessage(
            id: _nextId++,
            errorKey: 'assistant_failed_msg',
          ),
        ],
      );
    } finally {
      state = state.copyWith(clearConfirmingId: true);
    }
  }

  /// إلغاء (`cancel`) أو إيقاف (`stop`) بطاقة اقتراح — البطاقة
  /// تُقفل محليًا على أي حال حتى لو فشل نداء الخادم (مرآة الويب).
  Future<void> cancelProposal(
    ChatProposalMessage message, {
    required bool stop,
  }) async {
    try {
      final teacherId = await _teacherId();
      await _service.stopRun(
        teacherId,
        message.runId,
        stop ? AssistantStopMode.stop : AssistantStopMode.cancel,
      );
    } catch (_) {
      // البطاقة تُقفل محليًا على أي حال.
    }
    // لا فقاعة منفصلة بنفس الرسالة: البطاقة تنكمش لسطر حالة
    // يعرض «اتلغى/اتوقف» (مرآة الويب — إصلاح تكرار 2026-12-04).
    final nextState = stop ? ProposalState.stopped : ProposalState.cancelled;
    state = state.copyWith(messages: _replaceProposal(message.id, nextState));
  }

  /// فتح منتقي المجموعة — الاستعلام كسول عند الفتح فقط (مرآة
  /// `enabled: picker !== null` في الويب).
  Future<void> openPicker(QuickPickerKind kind) async {
    if (state.pickerKind == kind) {
      state = state.copyWith(clearPickerKind: true);
      return;
    }
    state = state.copyWith(pickerKind: kind, groupsLoading: true);
    try {
      final teacherId = await _teacherId();
      final groups = await _service.assistantGroups(teacherId);
      state = state.copyWith(groups: groups, groupsLoading: false);
    } catch (_) {
      state = state.copyWith(groups: const [], groupsLoading: false);
    }
  }

  void closePicker() {
    if (state.pickerKind != null) {
      state = state.copyWith(clearPickerKind: true);
    }
  }

  /// اختيار مجموعة من المنتقي: واجب/حصص ← إرسال النص المنمّط؛
  /// توليد ← تعبئة مسبقة فقط (مرآة `pickGroup` في الويب). النص
  /// المنمّط يبنيه الـView (عنده `l10n`) ويمرّره جاهزًا.
  void pickGroup(AssistantGroup group, String templatedText) {
    final kind = state.pickerKind;
    if (kind == null) return;
    state = state.copyWith(clearPickerKind: true);
    switch (kind) {
      case QuickPickerKind.homework:
      case QuickPickerKind.sessions:
        unawaited(send(templatedText));
      case QuickPickerKind.generate:
        state = state.copyWith(
          prefill: templatedText,
          prefillNonce: state.prefillNonce + 1,
        );
    }
  }

  /// تعبئة مسبقة في صندوق الكتابة (إضافة طالب / توليد حصص) —
  /// بلا إرسال.
  void prefill(String text) {
    state = state.copyWith(
      prefill: text,
      prefillNonce: state.prefillNonce + 1,
    );
  }
}

final assistantChatViewModelProvider =
    NotifierProvider<AssistantChatViewModel, AssistantChatState>(
  AssistantChatViewModel.new,
);
