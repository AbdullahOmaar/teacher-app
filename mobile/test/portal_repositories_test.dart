// اختبارات تنفيذات البوابات/الامتحانات — عقود v2.1 §8-5.
// FakeSupabaseService من data_layer_test.dart (جداول + RPCs جاهزة).
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/portal/data/exams_repository_impl.dart';
import 'package:mister/features/portal/data/portal_auth_service.dart';
import 'package:mister/features/portal/data/portal_repository_impl.dart';
import 'package:mister/features/portal/domain/models/exam.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/features/portal/domain/portal_helpers.dart';

import 'data_layer_test.dart';

void main() {
  group('PortalAuthServiceImpl', () {
    test('login returns session; {error} → portal_login_error', () async {
      final service = FakeSupabaseService();
      final auth = PortalAuthServiceImpl(service);
      service.rpcResults['portal_login'] = {
        'session_token': 'tok-1',
        'role': 'guardian',
        'username': 'g-1',
        'teacher_id': 't-1',
        'student_id': 'st-1',
        'students': [
          {'id': 'st-1', 'name': 'طالب', 'code': 'T-001'},
        ],
      };
      final outcome = await auth.login('g-1', 'secret12');
      final result = (outcome as PortalLoginSession).result;
      expect(result.sessionToken, 'tok-1');
      expect(result.role, PortalAccountRole.guardian);
      expect(result.students.single.code, 'T-001');
      expect(service.rpcCalls.single.name, 'portal_login');
      expect(service.rpcCalls.single.params, {
        'p_username': 'g-1',
        'p_password': 'secret12',
      });

      service.rpcResults['portal_login'] = {'error': 'invalid credentials'};
      await expectLater(
        auth.login('g-1', 'wrong'),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'portal_login_error',
          ),
        ),
      );
    });

    test('Multi-centre sign-in selects the requested account on the server', () async {
      final service = FakeSupabaseService();
      final auth = PortalAuthServiceImpl(service);
      service.rpcResults['portal_login'] = {
        'needs_choice': true,
        'choices': [
          {'account_id': 'a1', 'teacher_id': 't1', 'teacher_name': 'First', 'role': 'guardian',},
          {'account_id': 'a2', 'teacher_id': 't2', 'teacher_name': 'Second', 'role': 'guardian',},
          {'account_id': 'invalid'},
        ],
      };
      final start = await auth.login('guardian', 'fixture-only');
      expect((start as PortalLoginChoices).choices.map((c) => c.accountId), ['a1', 'a2'],);
      service.rpcResults['portal_login_choose'] = {
        'session_token': 'test-session', 'role': 'guardian',
        'username': 'guardian', 'teacher_id': 't2',
      };
      final result = await auth.chooseCentre('guardian', 'fixture-only', 'a2');
      expect(result.teacherId, 't2');
      expect(service.rpcCalls.last.name, 'portal_login_choose');
      expect(service.rpcCalls.last.params['p_account_id'], 'a2');
    });

    test('claimGuardian: session vs legacy; {error} → claim error',
        () async {
      final service = FakeSupabaseService();
      final auth = PortalAuthServiceImpl(service);
      service.rpcResults['portal_account_claim_guardian'] = {
        'session_token': 'tok-9',
        'account_id': 'acc-1',
        'username': 'g-1',
      };
      final session = await auth.claimGuardian(
        rawToken: 'raw',
        studentId: 'st-1',
        password: 'secret12',
      );
      expect(session.kind, ClaimKind.session);
      expect(session.sessionToken, 'tok-9');

      service.rpcResults['portal_account_claim_guardian'] = {
        'username': 'g-1',
      };
      final legacy = await auth.claimGuardian(
        rawToken: 'raw',
        studentId: 'st-1',
        password: 'secret12',
      );
      expect(legacy.kind, ClaimKind.legacy);
      expect(legacy.sessionToken, isNull);

      service.rpcResults['portal_account_claim_guardian'] = {
        'error': 'link expired',
      };
      await expectLater(
        auth.claimGuardian(
          rawToken: 'raw',
          studentId: 'st-1',
          password: 'secret12',
        ),
        throwsA(
          isA<AppError>().having((e) => e.arbKey, 'arbKey', 'portal_claim_error'),
        ),
      );
    });

    test('logout swallows errors (best-effort)', () async {
      final service = FakeSupabaseService();
      final auth = PortalAuthServiceImpl(service);
      service.errorToThrow = Exception('boom');
      await auth.logout('tok-1');
    });

    test('overview null data → invalid link error', () async {
      final service = FakeSupabaseService();
      final repo = PortalRepositoryImpl(service);
      await expectLater(
        repo.overviewByToken('raw', 'st-1'),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'portal_link_invalid_error',
          ),
        ),
      );
    });
  });

  group('PortalRepositoryImpl.createGuardianToken', () {
    test('linked guardian → token row hashed, expires in future', () async {
      final service = FakeSupabaseService();
      service.tables['guardian_students'] = [
        {
          'teacher_id': 't-1',
          'student_id': 'st-1',
          'guardian_id': 'gdn-1',
        },
      ];
      final repo = PortalRepositoryImpl(service);
      final created = await repo.createGuardianToken('t-1', 'st-1');
      expect(created.rawToken, isNotEmpty);
      final insert = service.inserts.singleWhere(
        (i) => i.table == 'guardian_access_tokens',
      );
      expect(insert.values['token_hash'], sha256Hex(created.rawToken));
      expect(insert.values['guardian_id'], 'gdn-1');
      final expires = DateTime.parse(insert.values['expires_at'] as String);
      expect(expires.isAfter(DateTime.now()), isTrue);
      expect(created.row.studentId, 'st-1');
    });

    test('no phone anywhere → portal_no_guardian_phone_error', () async {
      final service = FakeSupabaseService();
      service.tables['guardian_students'] = [];
      service.tables['students'] = [
        {
          'id': 'st-1',
          'teacher_id': 't-1',
          'name': 'طالب',
          'guardian_name': null,
          'guardian_phone': null,
          'phone': null,
        },
      ];
      final repo = PortalRepositoryImpl(service);
      await expectLater(
        repo.createGuardianToken('t-1', 'st-1'),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'portal_api_no_guardian_phone_error',
          ),
        ),
      );
    });

    test('creates guardian from student fields when unlinked', () async {
      final service = FakeSupabaseService();
      service.tables['guardian_students'] = [];
      service.tables['students'] = [
        {
          'id': 'st-1',
          'teacher_id': 't-1',
          'name': 'أحمد محمد',
          'guardian_name': null,
          'guardian_phone': '01012345678',
          'phone': null,
        },
      ];
      service.tables['guardians'] = [];
      final repo = PortalRepositoryImpl(service);
      final created = await repo.createGuardianToken('t-1', 'st-1');
      final guardianInsert = service.inserts.singleWhere(
        (i) => i.table == 'guardians',
      );
      expect(guardianInsert.values['phone'], '01012345678');
      expect(guardianInsert.values['display_name'], 'ولي أمر أحمد');
      expect(created.row.guardianId, 'new-id');
    });
  });

  group('PortalRepositoryImpl.submitProof', () {
    test('validations first: amount, method, size', () async {
      final service = FakeSupabaseService();
      final repo = PortalRepositoryImpl(service);
      await expectLater(
        repo.submitProof(
          'raw',
          'st-1',
          amount: 0,
          method: PaymentMethod.vodafoneCash,
          imageBytes: [1, 2, 3],
          ext: 'jpg',
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'portal_proof_error_invalid_amount',
          ),
        ),
      );
      await expectLater(
        repo.submitProof(
          'raw',
          'st-1',
          amount: 100,
          method: PaymentMethod.cash,
          imageBytes: [1, 2, 3],
          ext: 'jpg',
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'portal_proof_error_invalid_method',
          ),
        ),
      );
      await expectLater(
        repo.submitProof(
          'raw',
          'st-1',
          amount: 100,
          method: PaymentMethod.instapay,
          imageBytes: List.filled(5 * 1024 * 1024 + 1, 0),
          ext: 'jpg',
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'portal_proof_error_too_large',
          ),
        ),
      );
      expect(service.rpcCalls, isEmpty);
    });

    test('happy path: create → upload → confirm', () async {
      final service = FakeSupabaseService();
      service.rpcResults['portal_create_payment_proof'] = {
        'proof_id': 'p-1',
        'storage_path': 't-1/p-1.jpg',
      };
      final repo = PortalRepositoryImpl(service);
      await repo.submitProof(
        'raw',
        'st-1',
        amount: 250,
        method: PaymentMethod.vodafoneCash,
        imageBytes: [1, 2, 3],
        ext: 'jpg',
      );
      expect(service.lastUpload?.bucket, 'payment-proofs');
      expect(service.lastUpload?.path, 't-1/p-1.jpg');
      expect(service.lastUpload?.contentType, 'image/jpeg');
      expect(
        service.rpcCalls.map((c) => c.name),
        ['portal_create_payment_proof', 'portal_confirm_payment_proof'],
      );
      expect(
        service.rpcCalls.last.params['p_proof_id'],
        'p-1',
      );
    });

    test('create {error} maps to proof error; upload failure cleans up',
        () async {
      final service = FakeSupabaseService();
      service.rpcResults['portal_create_payment_proof'] = {
        'error': 'invalid amount',
      };
      final repo = PortalRepositoryImpl(service);
      await expectLater(
        repo.submitProof(
          'raw',
          'st-1',
          amount: 100,
          method: PaymentMethod.instapay,
          imageBytes: [1, 2, 3],
          ext: 'jpg',
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'portal_proof_error_invalid_amount',
          ),
        ),
      );

      service.rpcResults['portal_create_payment_proof'] = {
        'proof_id': 'p-2',
        'storage_path': 't-1/p-2.jpg',
      };
      service.uploadErrorToThrow = Exception('storage down');
      await expectLater(
        repo.submitProof(
          'raw',
          'st-1',
          amount: 100,
          method: PaymentMethod.instapay,
          imageBytes: [1, 2, 3],
          ext: 'jpg',
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'portal_proof_error_upload_failed',
          ),
        ),
      );
      // الصف اليتيم اتمسح best-effort قبل رمي خطأ الرفع.
      expect(
        service.rpcCalls.map((c) => c.name),
        contains('portal_delete_payment_proof'),
      );
    });
  });

  group('ExamsRepositoryImpl', () {
    test('createLink revokes active tokens first, then inserts', () async {
      final service = FakeSupabaseService();
      service.tables['online_exam_tokens'] = [
        {
          'id': 'et-old',
          'teacher_id': 't-1',
          'exam_id': 'ex-1',
          'expires_at': DateTime.now()
              .add(const Duration(days: 5))
              .toIso8601String(),
          'revoked_at': null,
          'last_used_at': null,
          'created_at': '2026-11-29T00:00:00.000Z',
        },
        {
          'id': 'et-dead',
          'teacher_id': 't-1',
          'exam_id': 'ex-1',
          'expires_at': DateTime.now()
              .subtract(const Duration(days: 1))
              .toIso8601String(),
          'revoked_at': null,
          'last_used_at': null,
          'created_at': '2026-11-29T00:00:00.000Z',
        },
      ];
      final repo = ExamsRepositoryImpl(service);
      final link = await repo.createLink('t-1', 'ex-1', null);
      // النشط بس اتبطل؛ المنتهي أصلًا ما اتلمسش.
      expect(service.updates.length, 1);
      expect(service.updates.single.table, 'online_exam_tokens');
      expect(service.updates.single.filters['id'], 'et-old');
      expect(service.updates.single.values['revoked_at'], isNotNull);
      final insert = service.inserts.singleWhere(
        (i) => i.table == 'online_exam_tokens',
      );
      expect(insert.values['token_hash'], sha256Hex(link.rawToken));
      expect(link.expiresAt, insert.values['expires_at']);
    });

    test('update validates before any call', () async {
      final service = FakeSupabaseService();
      final repo = ExamsRepositoryImpl(service);
      await expectLater(
        repo.update(
          't-1',
          'ex-1',
          const OnlineExamInput(maxAttempts: 0),
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'exams_api_error_max_attempts',
          ),
        ),
      );
      expect(service.inserts, isEmpty);
    });

    test('startAttempt maps business errors; submit expired → time error',
        () async {
      final service = FakeSupabaseService();
      final repo = ExamsRepositoryImpl(service);
      service.rpcResults['exam_start_attempt'] = {
        'error': 'student code not found',
      };
      await expectLater(
        repo.startAttempt('raw', 'WRONG'),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'exam_error_code_not_found',
          ),
        ),
      );

      service.rpcResults['exam_submit_attempt'] = {'expired': true};
      await expectLater(
        repo.submitAttempt('raw', 'att-1', {'q-1': 'a'}),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'exam_error_time_expired',
          ),
        ),
      );

      service.rpcResults['exam_submit_attempt'] = {
        'already_submitted': false,
        'score': 8,
        'max_score': 10,
        'pct': 80,
        'passed': true,
        'attempt_no': 1,
        'attempts_used': 1,
        'attempts_left': 0,
        'review': null,
      };
      final result = await repo.submitAttempt('raw', 'att-1', {'q-1': 'a'});
      expect(result.score, 8);
      expect(result.passed, isTrue);
      expect(result.review, isNull);
    });
  });
}
