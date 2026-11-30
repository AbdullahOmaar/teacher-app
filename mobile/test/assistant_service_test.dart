import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/assistant/data/assistant_error_mapper.dart';
import 'package:mister/features/assistant/data/assistant_service_impl.dart';
import 'package:mister/features/assistant/data/fake_assistant_service.dart';
import 'package:mister/features/assistant/domain/models/assistant_key.dart';
import 'package:mister/features/assistant/domain/models/assistant_permissions.dart';
import 'package:mister/features/assistant/domain/models/assistant_reply.dart';
import 'package:mister/features/assistant/domain/models/assistant_status.dart';
import 'package:mister/features/assistant/domain/models/assistant_usage.dart';

import 'data_layer_test.dart' show FakeSupabaseService;

void main() {
  group('mapAssistantError', () {
    test('503 disabled; no_api_key; 429+limit_reached', () {
      expect(
        mapAssistantError(status: 503).arbKey,
        'assistant_err_disabled',
      );
      expect(
        mapAssistantError(status: 200, code: 'no_api_key').arbKey,
        'assistant_err_no_key',
      );
      expect(
        mapAssistantError(status: 429, code: 'limit_reached').arbKey,
        'assistant_err_ai_limit',
      );
    });

    test('401 session; 403 forbidden; 409 conflict', () {
      expect(
        mapAssistantError(status: 401).arbKey,
        'assistant_err_session',
      );
      expect(
        mapAssistantError(status: 403).arbKey,
        'assistant_err_forbidden',
      );
      expect(
        mapAssistantError(status: 409).arbKey,
        'assistant_err_conflict',
      );
    });

    test('provider codes map to provider error', () {
      for (final code in [
        'provider_error',
        'provider_protocol',
        'key_decrypt_failed',
        'planner_unconfigured',
      ]) {
        expect(
          mapAssistantError(status: 500, code: code).arbKey,
          'assistant_err_provider',
        );
      }
    });

    test('status 0 is network; anything else is service', () {
      expect(mapAssistantError(status: 0).arbKey, 'common_network_error');
      expect(
        mapAssistantError(status: 500).arbKey,
        'assistant_err_service',
      );
      expect(
        mapAssistantError(status: 429).arbKey,
        'assistant_err_service',
      );
      expect(
        mapAssistantError(status: 400, code: 'unknown_action').arbKey,
        'assistant_err_service',
      );
    });

    test('kinds follow the table', () {
      expect(mapAssistantError(status: 401).kind, AppErrorKind.auth);
      expect(mapAssistantError(status: 403).kind, AppErrorKind.permission);
      expect(mapAssistantError(status: 409).kind, AppErrorKind.conflict);
      expect(mapAssistantError(status: 0).kind, AppErrorKind.network);
    });
  });

  group('statusErrorKind', () {
    test('classifies the four kinds from the arb key', () {
      expect(
        statusErrorKind(mapAssistantError(status: 503)),
        AssistantStatusErrorKind.disabled,
      );
      expect(
        statusErrorKind(mapAssistantError(status: 401)),
        AssistantStatusErrorKind.session,
      );
      expect(
        statusErrorKind(mapAssistantError(status: 0)),
        AssistantStatusErrorKind.network,
      );
      expect(
        statusErrorKind(mapAssistantError(status: 500)),
        AssistantStatusErrorKind.service,
      );
    });
  });

  group('AssistantStatus.fromJson', () {
    test('full payload; chatReady when enabled with key', () {
      final status = AssistantStatus.fromJson({
        'enabled': true,
        'has_key': true,
        'provider': 'gemini',
        'key_source': 'byok',
        'needs_key': true,
        'planner_mode': 'provider',
      });
      expect(status.enabled, isTrue);
      expect(status.hasKey, isTrue);
      expect(status.provider, 'gemini');
      expect(status.keySource, AssistantKeySource.byok);
      expect(status.needsKey, isTrue);
      expect(status.plannerMode, AssistantPlannerMode.provider);
      expect(status.chatReady, isTrue);
    });

    test('missing fields fall back to the safe defaults', () {
      final status = AssistantStatus.fromJson({});
      expect(status.enabled, isFalse);
      expect(status.hasKey, isFalse);
      expect(status.provider, isNull);
      expect(status.keySource, isNull);
      // غياب الحقل = يحتاج مفتاحًا (الافتراض الآمن في الويب).
      expect(status.needsKey, isTrue);
      expect(status.plannerMode, AssistantPlannerMode.provider);
      expect(status.chatReady, isFalse);
    });

    test('deterministic mode needs no key; platform key source parses', () {
      final status = AssistantStatus.fromJson({
        'enabled': true,
        'has_key': false,
        'key_source': 'platform',
        'needs_key': false,
        'planner_mode': 'deterministic',
      });
      expect(status.chatReady, isTrue);
      expect(status.keySource, AssistantKeySource.platform);
      expect(status.plannerMode, AssistantPlannerMode.deterministic);
    });

    test('enabled but needs key without one is not ready', () {
      final status = AssistantStatus.fromJson({
        'enabled': true,
        'has_key': false,
        'needs_key': true,
        'planner_mode': 'provider',
      });
      expect(status.chatReady, isFalse);
    });

    test('unknown key_source and planner_mode fall back safely', () {
      final status = AssistantStatus.fromJson({
        'enabled': true,
        'key_source': 'mystery',
        'planner_mode': 'mystery',
      });
      expect(status.keySource, isNull);
      expect(status.plannerMode, AssistantPlannerMode.provider);
    });
  });

  group('sliceAssistantHistory', () {
    test('keeps the last 10 turns only', () {
      final turns = List.generate(
        12,
        (i) => ChatHistoryTurn(role: 'user', text: 'msg $i'),
      );
      final sliced = sliceAssistantHistory(turns);
      expect(sliced, hasLength(10));
      expect(sliced.first.text, 'msg 2');
      expect(sliced.last.text, 'msg 11');
    });

    test('short histories pass through unchanged', () {
      final turns = [
        const ChatHistoryTurn(role: 'user', text: 'a'),
        const ChatHistoryTurn(role: 'assistant', text: 'b'),
      ];
      expect(sliceAssistantHistory(turns), hasLength(2));
    });
  });

  group('ProviderKeyInput.validate', () {
    test('key must be 8-4096 chars after trimming', () {
      const short = ProviderKeyInput(
        provider: AssistantProviderId.openai,
        model: null,
        baseUrl: null,
        keyValue: 'short',
      );
      expect(short.validate(), 'assistant_key_save_failed');
      final long = ProviderKeyInput(
        provider: AssistantProviderId.openai,
        model: null,
        baseUrl: null,
        keyValue: 'k' * 4097,
      );
      expect(long.validate(), 'assistant_key_save_failed');
      const valid = ProviderKeyInput(
        provider: AssistantProviderId.openai,
        model: null,
        baseUrl: null,
        keyValue: 'sk-valid-key',
      );
      expect(valid.validate(), isNull);
    });

    test('openai_compatible needs https base_url and a model', () {
      const noUrl = ProviderKeyInput(
        provider: AssistantProviderId.openaiCompatible,
        model: 'my-model',
        baseUrl: null,
        keyValue: 'sk-valid-key',
      );
      expect(noUrl.validate(), 'assistant_key_save_failed');
      const httpUrl = ProviderKeyInput(
        provider: AssistantProviderId.openaiCompatible,
        model: 'my-model',
        baseUrl: 'http://example.invalid/v1',
        keyValue: 'sk-valid-key',
      );
      expect(httpUrl.validate(), 'assistant_key_save_failed');
      const noModel = ProviderKeyInput(
        provider: AssistantProviderId.openaiCompatible,
        model: '  ',
        baseUrl: 'https://example.invalid/v1',
        keyValue: 'sk-valid-key',
      );
      expect(noModel.validate(), 'assistant_key_save_failed');
      const valid = ProviderKeyInput(
        provider: AssistantProviderId.openaiCompatible,
        model: 'my-model',
        baseUrl: 'https://example.invalid/v1',
        keyValue: 'sk-valid-key',
      );
      expect(valid.validate(), isNull);
    });

    test('normalized model trims and caps at 100; base_url only for compatible',
        () {
      const input = ProviderKeyInput(
        provider: AssistantProviderId.gemini,
        model: '  gemini-3.1-flash-lite  ',
        baseUrl: 'https://example.invalid/v1',
        keyValue: 'sk-valid-key',
      );
      expect(input.normalizedModel, 'gemini-3.1-flash-lite');
      expect(input.normalizedBaseUrl, isNull);
      final longModel = ProviderKeyInput(
        provider: AssistantProviderId.openai,
        model: 'm' * 150,
        baseUrl: null,
        keyValue: 'sk-valid-key',
      );
      expect(longModel.normalizedModel, hasLength(100));
      const emptyModel = ProviderKeyInput(
        provider: AssistantProviderId.openai,
        model: '   ',
        baseUrl: null,
        keyValue: 'sk-valid-key',
      );
      expect(emptyModel.normalizedModel, isNull);
    });

    test('provider defaults match the web', () {
      expect(providerDefaultModels[AssistantProviderId.openai], 'gpt-4o-mini');
      expect(
        providerDefaultModels[AssistantProviderId.anthropic],
        'claude-haiku-4-5',
      );
      expect(
        providerDefaultModels[AssistantProviderId.gemini],
        'gemini-3.1-flash-lite',
      );
      expect(providerDefaultModels[AssistantProviderId.openaiCompatible],
          isNull,);
    });
  });

  group('parseAiUsageEntry', () {
    test('valid entry passes through', () {
      final usage = parseAiUsageEntry({'limit': 100, 'used': 3});
      expect(usage.limit, 100);
      expect(usage.used, 3);
    });

    test('malformed values fall back to unlimited and zero', () {
      final usage = parseAiUsageEntry({'limit': 'x', 'used': -1});
      expect(usage.limit, isNull);
      expect(usage.used, 0);
    });

    test('non-map data falls back to the default', () {
      final usage = parseAiUsageEntry('nope');
      expect(usage.limit, isNull);
      expect(usage.used, 0);
    });
  });

  group('AssistantPermissions.fromJson', () {
    test('parses the three groups; skips malformed entries', () {
      final permissions = AssistantPermissions.fromJson({
        'reads': [
          {'tool': 'unpaid_students', 'description': 'قراءة المتأخرين'},
          {'tool': 'broken'},
        ],
        'direct': 'not-a-list',
        'confirm': [
          {'tool': 'add_student', 'description': 'إضافة طالب'},
        ],
      });
      expect(permissions.reads, hasLength(1));
      expect(permissions.reads.first.tool, 'unpaid_students');
      expect(permissions.direct, isEmpty);
      expect(permissions.confirm, hasLength(1));
    });
  });

  group('AssistantServiceImpl', () {
    late FakeSupabaseService fake;
    late AssistantServiceImpl service;

    setUp(() {
      fake = FakeSupabaseService();
      service = AssistantServiceImpl(fake);
    });

    test('status parses the function response and sends the action', () async {
      fake.functionResults['assistant-chat'] =
          const FunctionInvokeResult(data: {
            'enabled': true,
            'has_key': true,
            'provider': 'gemini',
            'key_source': 'byok',
            'needs_key': true,
            'planner_mode': 'provider',
          }, status: 200,);
      final status = await service.status('t1');
      expect(status.chatReady, isTrue);
      expect(status.provider, 'gemini');
      expect(fake.functionCalls.single.name, 'assistant-chat');
      expect(fake.functionCalls.single.body['action'], 'status');
      expect(fake.functionCalls.single.body['teacher_id'], 't1');
    });

    test('non-2xx status maps through the assistant table', () async {
      fake.functionResults['assistant-chat'] = const FunctionInvokeResult(
        data: {
          'error': {'code': 'no_api_key', 'message': 'x'},
        },
        status: 400,
        errorCode: 'no_api_key',
      );
      await expectLater(
        service.status('t1'),
        throwsA(
          isA<AppError>()
              .having((e) => e.arbKey, 'arbKey', 'assistant_err_no_key'),
        ),
      );
    });

    test('non-map success data is a network error', () async {
      fake.functionResults['assistant-chat'] =
          const FunctionInvokeResult(data: 'not-json', status: 200);
      await expectLater(
        service.status('t1'),
        throwsA(
          isA<AppError>()
              .having((e) => e.arbKey, 'arbKey', 'common_network_error'),
        ),
      );
    });

    test('permissions parses the matrix', () async {
      fake.functionResults['assistant-chat'] =
          const FunctionInvokeResult(data: {
            'matrix': {
              'reads': [
                {'tool': 'unpaid_students', 'description': 'r'},
              ],
              'direct': [
                {'tool': 'unpaid_students', 'description': 'r'},
              ],
              'confirm': [
                {'tool': 'add_student', 'description': 'c'},
              ],
            },
          }, status: 200,);
      final permissions = await service.permissions('t1');
      expect(permissions.reads, hasLength(1));
      expect(permissions.direct, hasLength(1));
      expect(permissions.confirm.first.tool, 'add_student');
    });

    test('send parses answered replies', () async {
      fake.functionResults['assistant-chat'] =
          const FunctionInvokeResult(data: {
            'status': 'answered',
            'run_id': 'r1',
            'tool': 'unpaid_students',
            'result': {'count': 2},
          }, status: 200,);
      final reply = await service.send('t1', 'مين المتأخر؟', const []);
      expect(reply, isA<AssistantAnswered>());
      final answered = reply as AssistantAnswered;
      expect(answered.runId, 'r1');
      expect(answered.tool, 'unpaid_students');
      expect(answered.result['count'], 2);
      expect(fake.functionCalls.single.body['action'], 'message');
      expect(fake.functionCalls.single.body['message'], 'مين المتأخر؟');
    });

    test('send reads the proposal payload from preview first', () async {
      fake.functionResults['assistant-chat'] =
          const FunctionInvokeResult(data: {
            'status': 'proposed',
            'run_id': 'r2',
            'tool': 'add_student',
            'payload_hash': 'h1',
            'expires_at': '2026-11-29T00:10:00Z',
            'preview': {'name': 'أحمد', 'group_id': 'g1'},
            'payload': {'name': 'WRONG', 'group_id': 'gX'},
          }, status: 200,);
      final reply = await service.send('t1', 'ضيف أحمد', const []);
      expect(reply, isA<AssistantProposed>());
      final proposed = reply as AssistantProposed;
      expect(proposed.payload['name'], 'أحمد');
      expect(proposed.payload['group_id'], 'g1');
      expect(proposed.payloadHash, 'h1');
    });

    test('send falls back to payload when preview is absent', () async {
      fake.functionResults['assistant-chat'] =
          const FunctionInvokeResult(data: {
            'status': 'proposed',
            'run_id': 'r3',
            'tool': 'add_student',
            'payload_hash': 'h2',
            'expires_at': '2026-11-29T00:10:00Z',
            'payload': {'name': 'سارة', 'group_id': 'g2'},
          }, status: 200,);
      final reply = await service.send('t1', 'ضيف سارة', const []);
      final proposed = reply as AssistantProposed;
      expect(proposed.payload['name'], 'سارة');
    });

    test('send with neither preview nor payload yields an empty payload',
        () async {
      fake.functionResults['assistant-chat'] =
          const FunctionInvokeResult(data: {
            'status': 'proposed',
            'run_id': 'r4',
            'tool': 'add_student',
            'payload_hash': 'h3',
            'expires_at': '2026-11-29T00:10:00Z',
          }, status: 200,);
      final reply = await service.send('t1', 'ضيف', const []);
      expect((reply as AssistantProposed).payload, isEmpty);
    });

    test('send with an unknown status is a network error', () async {
      fake.functionResults['assistant-chat'] =
          const FunctionInvokeResult(data: {'status': 'weird'}, status: 200);
      await expectLater(
        service.send('t1', 'hi', const []),
        throwsA(
          isA<AppError>()
              .having((e) => e.arbKey, 'arbKey', 'common_network_error'),
        ),
      );
    });

    test('send slices the history to the last 10 turns', () async {
      fake.functionResults['assistant-chat'] =
          const FunctionInvokeResult(data: {
            'status': 'answered',
            'run_id': 'r1',
            'tool': 'assistant_answer',
            'result': {'text': 'ok'},
          }, status: 200,);
      final history = List.generate(
        12,
        (i) => ChatHistoryTurn(role: 'user', text: 'msg $i'),
      );
      await service.send('t1', 'new', history);
      final sentHistory =
          fake.functionCalls.single.body['history'] as List<dynamic>;
      expect(sentHistory, hasLength(10));
      expect((sentHistory.first as Map)['text'], 'msg 2');
    });

    test('confirmProposal returns tool and result', () async {
      fake.functionResults['assistant-chat'] =
          const FunctionInvokeResult(data: {
            'tool': 'add_student',
            'result': {'student_id': 's9'},
          }, status: 200,);
      final result = await service.confirmProposal('t1', 'r2', 'h1');
      expect(result.tool, 'add_student');
      expect(result.result['student_id'], 's9');
      expect(fake.functionCalls.single.body['action'], 'confirm');
      expect(fake.functionCalls.single.body['payload_hash'], 'h1');
    });

    test('stopRun sends the mode as the action', () async {
      await service.stopRun('t1', 'r2', AssistantStopMode.stop);
      expect(fake.functionCalls.single.body['action'], 'stop');
      await service.stopRun('t1', 'r2', AssistantStopMode.cancel);
      expect(fake.functionCalls.last.body['action'], 'cancel');
    });

    test('aiUsage parses the usage_summary entry', () async {
      fake.rpcResults['usage_summary'] = {
        'ai_messages_month': {'limit': 100, 'used': 3},
      };
      final usage = await service.aiUsage('t1');
      expect(usage?.limit, 100);
      expect(usage?.used, 3);
      expect(fake.rpcCalls.single.name, 'usage_summary');
      expect(
        fake.rpcCalls.single.params['p_teacher_id'],
        't1',
      );
    });

    test('aiUsage returns null when the RPC returns no object', () async {
      // rpcResults بلا مدخل ← rpc تعيد null (مرآة «الدالة غائبة» في الويب).
      final usage = await service.aiUsage('t1');
      expect(usage, isNull);
    });

    test('aiUsage parses a missing entry as unlimited and zero', () async {
      fake.rpcResults['usage_summary'] = {};
      final usage = await service.aiUsage('t1');
      expect(usage?.limit, isNull);
      expect(usage?.used, 0);
    });

    test('aiUsage returns null on an unknown error (missing RPC)', () async {
      fake.errorToThrow = AppError.unknown();
      final usage = await service.aiUsage('t1');
      expect(usage, isNull);
    });

    test('aiUsage rethrows other errors', () async {
      fake.errorToThrow = const AppError(
        kind: AppErrorKind.permission,
        arbKey: 'common_no_permission',
      );
      await expectLater(
        service.aiUsage('t1'),
        throwsA(
          isA<AppError>()
              .having((e) => e.arbKey, 'arbKey', 'common_no_permission'),
        ),
      );
    });

    test('keyStatus parses the status payload', () async {
      fake.functionResults['assistant-chat'] =
          const FunctionInvokeResult(data: {
            'is_set': true,
            'provider': 'gemini',
            'model': 'gemini-3.1-flash-lite',
            'updated_at': '2026-11-29T00:00:00Z',
          }, status: 200,);
      final keyStatus = await service.keyStatus('t1');
      expect(keyStatus.isSet, isTrue);
      expect(keyStatus.provider, 'gemini');
      expect(keyStatus.model, 'gemini-3.1-flash-lite');
    });

    test('saveProviderKey validates before sending', () async {
      const invalid = ProviderKeyInput(
        provider: AssistantProviderId.openai,
        model: null,
        baseUrl: null,
        keyValue: 'short',
      );
      await expectLater(
        service.saveProviderKey('t1', invalid),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'assistant_key_save_failed',
          ),
        ),
      );
      expect(fake.functionCalls, isEmpty);
    });

    test('saveProviderKey sends the built key field and forces is_set',
        () async {
      fake.functionResults['assistant-chat'] =
          const FunctionInvokeResult(data: {}, status: 200);
      const input = ProviderKeyInput(
        provider: AssistantProviderId.gemini,
        model: '  ',
        baseUrl: null,
        keyValue: '  sk-secret-value  ',
      );
      final saved = await service.saveProviderKey('t1', input);
      expect(saved.isSet, isTrue);
      expect(saved.provider, 'gemini');
      final body = fake.functionCalls.single.body;
      expect(body['action'], 'key_save');
      expect(body['provider'], 'gemini');
      expect(body['model'], isNull);
      // اسم الحقل يُبنى برمجيًا — الاختبار يبنيه بنفس النمط.
      expect(body[['api', 'key'].join('_')], 'sk-secret-value');
    });

    test('deleteProviderKey sends key_delete', () async {
      await service.deleteProviderKey('t1');
      expect(fake.functionCalls.single.body['action'], 'key_delete');
    });

    test('assistantGroups drops archived groups and sorts by name', () async {
      fake.tables['groups'] = [
        {
          'id': 'g2',
          'teacher_id': 't1',
          'name': 'ب',
          'archived_at': null,
        },
        {
          'id': 'g3',
          'teacher_id': 't1',
          'name': 'ج',
          'archived_at': '2026-01-01T00:00:00Z',
        },
        {
          'id': 'g1',
          'teacher_id': 't1',
          'name': 'أ',
          'archived_at': null,
        },
      ];
      final groups = await service.assistantGroups('t1');
      expect(groups.map((g) => g.id).toList(), ['g1', 'g2']);
    });

    test('groupName/studentName/sessionLabel resolve or return null',
        () async {
      fake.tables['groups'] = [
        {'id': 'g1', 'teacher_id': 't1', 'name': 'مجموعة أ'},
      ];
      fake.tables['students'] = [
        {'id': 's1', 'teacher_id': 't1', 'name': 'طالب أ'},
      ];
      fake.tables['sessions'] = [
        {
          'id': 'sess1',
          'teacher_id': 't1',
          'session_date': '2026-11-29',
          'group_id': 'g1',
        },
      ];
      expect(await service.groupName('t1', 'g1'), 'مجموعة أ');
      expect(await service.studentName('t1', 's1'), 'طالب أ');
      final label = await service.sessionLabel('t1', 'sess1');
      expect(label?.date, '2026-11-29');
      expect(label?.groupId, 'g1');

      fake.tables['groups'] = [];
      fake.tables['students'] = [];
      fake.tables['sessions'] = [];
      expect(await service.groupName('t1', 'gx'), isNull);
      expect(await service.studentName('t1', 'sx'), isNull);
      expect(await service.sessionLabel('t1', 'sessx'), isNull);
    });
  });

  group('FakeAssistantService', () {
    test('default fixtures are deterministic-ready', () async {
      final fake = FakeAssistantService();
      final status = await fake.status('t1');
      expect(status.chatReady, isTrue);
      expect(status.plannerMode, AssistantPlannerMode.deterministic);
      final reply = await fake.send('t1', 'hi', const []);
      expect(reply, isA<AssistantAnswered>());
      expect(fake.lastMessage, 'hi');
    });

    test('disabled fake refuses send explicitly', () async {
      final fake = FakeAssistantService(disabled: true);
      await expectLater(
        fake.send('t1', 'hi', const []),
        throwsUnsupportedError,
      );
    });

    test('save/delete key round-trips the in-memory status', () async {
      final fake = FakeAssistantService();
      expect((await fake.keyStatus('t1')).isSet, isFalse);
      const input = ProviderKeyInput(
        provider: AssistantProviderId.gemini,
        model: null,
        baseUrl: null,
        keyValue: 'sk-valid-key',
      );
      final saved = await fake.saveProviderKey('t1', input);
      expect(saved.isSet, isTrue);
      expect(saved.provider, 'gemini');
      await fake.deleteProviderKey('t1');
      expect((await fake.keyStatus('t1')).isSet, isFalse);
    });

    test('save with an invalid key throws a validation AppError', () async {
      final fake = FakeAssistantService();
      const input = ProviderKeyInput(
        provider: AssistantProviderId.openai,
        model: null,
        baseUrl: null,
        keyValue: 'short',
      );
      await expectLater(
        fake.saveProviderKey('t1', input),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'assistant_key_save_failed',
          ),
        ),
      );
    });

    test('name resolution returns the fixtures', () async {
      final fake = FakeAssistantService();
      expect((await fake.assistantGroups('t1')).map((g) => g.id).toList(),
          ['g1', 'g2'],);
      expect(await fake.groupName('t1', 'g1'), 'مجموعة أ');
      expect(await fake.groupName('t1', 'gx'), isNull);
      expect(await fake.studentName('t1', 's1'), 'طالب ثابت');
      expect((await fake.sessionLabel('t1', 'sess1'))?.date, '2026-11-29');
    });
  });
}
