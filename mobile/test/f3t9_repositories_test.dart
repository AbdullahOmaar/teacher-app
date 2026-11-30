import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/supabase_service.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/enrol/data/enrol_repository_impl.dart';
import 'package:mister/features/enrol/domain/enrol_models.dart';
import 'package:mister/features/feedback/data/feedback_models.dart';
import 'package:mister/features/feedback/data/teacher_feedback_repository_impl.dart';
import 'package:mister/features/portal/domain/portal_helpers.dart';

import 'data_layer_test.dart';

/// اختبارات F3-T9 — الريبو الحقيقي فوق `FakeSupabaseService`
/// (عقود v3.0 §9-6/§9-7 — مرآة `src/features/feedback/api.ts`
/// و`src/features/enrol/api.ts` حرفيًا).

const _networkError = AppError(
  kind: AppErrorKind.network,
  arbKey: 'common_network_error',
);

Map<String, dynamic> _feedbackRow({
  required String id,
  required String status,
  required String createdAt,
}) =>
    {
      'id': id,
      'teacher_id': 'teacher-1',
      'author_user_id': 'assistant-1',
      'kind': 'problem',
      'body': 'ملاحظة $id',
      'status': status,
      'created_at': createdAt,
      'updated_at': createdAt,
    };

void main() {
  group('TeacherFeedbackRepositoryImpl', () {
    test('list: الأحدث أولًا + حد 100 + فلتر المدرّس', () async {
      final service = FakeSupabaseService();
      service.tables['teacher_feedback'] = [
        _feedbackRow(
          id: 'fb-old',
          status: 'closed',
          createdAt: '2026-11-27T18:30:00Z',
        ),
        _feedbackRow(
          id: 'fb-new',
          status: 'new',
          createdAt: '2026-11-28T16:30:00Z',
        ),
        _feedbackRow(
          id: 'fb-other-teacher',
          status: 'new',
          createdAt: '2026-11-28T17:30:00Z',
        )..['teacher_id'] = 'teacher-2',
      ];
      final repo = TeacherFeedbackRepositoryImpl(service);
      final rows = await repo.list('teacher-1');
      expect(rows.map((r) => r.id), ['fb-new', 'fb-old']);
      expect(rows.first.kind, FeedbackKind.problem);
      expect(rows.first.status, FeedbackStatus.new_);
    });

    test('unreadCount: الجديدة فقط', () async {
      final service = FakeSupabaseService();
      service.tables['teacher_feedback'] = [
        _feedbackRow(id: 'a', status: 'new', createdAt: '2026-11-28T10:00:00Z'),
        _feedbackRow(id: 'b', status: 'new', createdAt: '2026-11-28T11:00:00Z'),
        _feedbackRow(id: 'c', status: 'read', createdAt: '2026-11-28T12:00:00Z'),
        _feedbackRow(id: 'd', status: 'closed', createdAt: '2026-11-28T13:00:00Z'),
      ];
      final repo = TeacherFeedbackRepositoryImpl(service);
      expect(await repo.unreadCount('teacher-1'), 2);
    });

    test('setStatus: تحديث بالقيمة السلكية + فلتر id', () async {
      final service = FakeSupabaseService();
      final repo = TeacherFeedbackRepositoryImpl(service);
      await repo.setStatus('fb-1', FeedbackStatus.read);
      expect(service.updates.single.table, 'teacher_feedback');
      expect(service.updates.single.values, {'status': 'read'});
      expect(service.updates.single.filters, {'id': 'fb-1'});
      await repo.setStatus('fb-1', FeedbackStatus.closed);
      expect(service.updates.last.values, {'status': 'closed'});
    });

    test('خطأ الشبكة يُعاد كما هو؛ والباقي ⇒ مفتاح القائمة/الحالة',
        () async {
      final service = FakeSupabaseService()..errorToThrow = _networkError;
      final repo = TeacherFeedbackRepositoryImpl(service);
      expect(
        () => repo.list('teacher-1'),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'common_network_error',
          ),
        ),
      );
      service.errorToThrow = const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'something_else',
      );
      expect(
        () => repo.list('teacher-1'),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'feedback_list_error',
          ),
        ),
      );
      expect(
        () => repo.setStatus('fb-1', FeedbackStatus.read),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'feedback_status_error',
          ),
        ),
      );
    });

    test('submit: نداء RPC بالمعاملات + نتيجة {id, status}', () async {
      final service = FakeSupabaseService();
      service.rpcResults['submit_teacher_feedback'] = {
        'id': 'fb-new-1',
        'status': 'new',
      };
      final repo = TeacherFeedbackRepositoryImpl(service);
      final result = await repo.submit(
        'teacher-1',
        FeedbackKind.problem,
        'رابط الحجز لا يفتح.',
      );
      expect(service.rpcCalls.single.name, 'submit_teacher_feedback');
      expect(service.rpcCalls.single.params, {
        'p_teacher_id': 'teacher-1',
        'p_kind': 'problem',
        'p_body': 'رابط الحجز لا يفتح.',
      });
      expect(result.id, 'fb-new-1');
      expect(result.status, FeedbackStatus.new_);
    });

    test('submit: تطبيع الحالة كما في الويب (غريبة ⇒ new)', () async {
      final service = FakeSupabaseService();
      final repo = TeacherFeedbackRepositoryImpl(service);
      service.rpcResults['submit_teacher_feedback'] = {
        'id': 'x',
        'status': 'weird',
      };
      expect(
        (await repo.submit('t', FeedbackKind.praise, 'شكرًا')).status,
        FeedbackStatus.new_,
      );
      service.rpcResults['submit_teacher_feedback'] = {
        'id': 'x',
        'status': 'read',
      };
      expect(
        (await repo.submit('t', FeedbackKind.other, 'أخرى')).status,
        FeedbackStatus.read,
      );
      // بلا صف ⇒ id فارغ + new (مرآة `submitFeedback`).
      service.rpcResults.remove('submit_teacher_feedback');
      final empty = await repo.submit('t', FeedbackKind.suggestion, 's');
      expect(empty.id, isEmpty);
      expect(empty.status, FeedbackStatus.new_);
    });

    test('submit: خطأ الشبكة يُعاد كما هو؛ والباقي ⇒ مفتاح الإرسال',
        () async {
      final service = FakeSupabaseService()..errorToThrow = _networkError;
      final repo = TeacherFeedbackRepositoryImpl(service);
      expect(
        () => repo.submit('t', FeedbackKind.problem, 'b'),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'common_network_error',
          ),
        ),
      );
      service.errorToThrow = const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'something_else',
      );
      expect(
        () => repo.submit('t', FeedbackKind.problem, 'b'),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'feedback_send_error',
          ),
        ),
      );
    });

    test('قيمة kind/status مجهولة ⇒ خطأ تحليل (بلا ابتلاع صامت)',
        () async {
      final service = FakeSupabaseService();
      service.tables['teacher_feedback'] = [
        _feedbackRow(id: 'x', status: 'weird', createdAt: '2026-11-28T10:00:00Z'),
      ];
      final repo = TeacherFeedbackRepositoryImpl(service);
      expect(() => repo.list('teacher-1'), throwsArgumentError);
    });
  });

  group('EnrolRepositoryImpl', () {
    setUpAll(() {
      AppConfig.webOriginForTest = 'https://teacher-app-prod.pages.dev';
    });
    tearDownAll(() {
      AppConfig.webOriginForTest = '';
    });

    test('myLink: صف موجود / null عند الغياب', () async {
      final service = FakeSupabaseService();
      final repo = EnrolRepositoryImpl(service);
      expect(await repo.myLink('teacher-1'), isNull);

      service.tables['enrolment_links'] = [
        {
          'teacher_id': 'teacher-1',
          'enabled': true,
          'last_used_at': '2026-11-28T16:30:00Z',
          'created_at': '2026-11-28T12:30:00Z',
          'updated_at': '2026-11-28T16:30:00Z',
        },
      ];
      final link = await repo.myLink('teacher-1');
      expect(link, isNotNull);
      expect(link!.enabled, isTrue);
      expect(link.lastUsedAt, DateTime.utc(2026, 11, 28, 16, 30));
    });

    test('generateLink: upsert على teacher_id + بصمة 64 سداسي + روابط',
        () async {
      final service = FakeSupabaseService();
      final repo = EnrolRepositoryImpl(service);
      final generated = await repo.generateLink('teacher-1');

      expect(service.lastUpsertOnConflict, 'teacher_id');
      final values = service.inserts.single.values;
      expect(values['teacher_id'], 'teacher-1');
      expect(values['enabled'], isTrue);
      final tokenHash = values['token_hash'] as String;
      expect(tokenHash, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(
        generated.link,
        startsWith('https://teacher-app-prod.pages.dev/book?t='),
      );
      expect(
        generated.centreLink,
        startsWith('https://teacher-app-prod.pages.dev/centre?t='),
      );
      // التوكن الخام في الرابط بصمته هي المخزنة.
      final rawToken = generated.link.split('t=').last;
      expect(sha256Hex(rawToken), tokenHash);
    });

    test('generateLink: بلا أصل ويب ⇒ enrol_no_origin', () async {
      AppConfig.webOriginForTest = '';
      try {
        final repo = EnrolRepositoryImpl(FakeSupabaseService());
        expect(
          () => repo.generateLink('teacher-1'),
          throwsA(
            isA<AppError>().having(
              (e) => e.arbKey,
              'arbKey',
              'enrol_no_origin',
            ),
          ),
        );
      } finally {
        AppConfig.webOriginForTest = 'https://teacher-app-prod.pages.dev';
      }
    });

    test('setEnabled: تحديث enabled + فلتر teacher_id', () async {
      final service = FakeSupabaseService();
      final repo = EnrolRepositoryImpl(service);
      await repo.setEnabled('teacher-1', false);
      expect(service.updates.single.table, 'enrolment_links');
      expect(service.updates.single.values['enabled'], isFalse);
      expect(service.updates.single.filters, {'teacher_id': 'teacher-1'});
    });

    test('خطأ الشبكة يُعاد كما هو؛ والباقي ⇒ مفتاح البطاقة', () async {
      final service = FakeSupabaseService()..errorToThrow = _networkError;
      final repo = EnrolRepositoryImpl(service);
      expect(
        () => repo.myLink('teacher-1'),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'common_network_error',
          ),
        ),
      );
      service.errorToThrow = const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'something_else',
      );
      expect(
        () => repo.myLink('teacher-1'),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'enrol_card_create_error',
          ),
        ),
      );
      expect(
        () => repo.setEnabled('teacher-1', true),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'enrol_card_toggle_error',
          ),
        ),
      );
    });
  });

  group('بنّاؤو روابط التسجيل (نقيون — مرآة api.ts)', () {
    test('buildEnrolLink', () {
      expect(
        buildEnrolLink('https://teacher-app-prod.pages.dev', 'tok123'),
        'https://teacher-app-prod.pages.dev/book?t=tok123',
      );
    });

    test('buildCentreLink: يستبدل /book ويحفظ الاستعلام', () {
      expect(
        buildCentreLink('https://teacher-app-prod.pages.dev/book?t=abc'),
        'https://teacher-app-prod.pages.dev/centre?t=abc',
      );
      expect(
        buildCentreLink('https://teacher-app-prod.pages.dev/book'),
        'https://teacher-app-prod.pages.dev/centre',
      );
      // بلا /book في المسار ⇒ null.
      expect(
        buildCentreLink('https://teacher-app-prod.pages.dev/t/me'),
        isNull,
      );
      expect(buildCentreLink('not-a-url'), isNull);
    });

    test('enrolShareWaUrl: ترميز النص في wa.me', () {
      final url = enrolShareWaUrl('احجز مكانك من صفحة الحجز دي: https://x/book?t=1');
      expect(url, startsWith('https://wa.me/?text='));
      expect(Uri.decodeComponent(url.split('text=').last), contains('https://x/book?t=1'));
    });

    test('generateEnrolToken: توكن base64url + بصمة SHA-256', () {
      final (:rawToken, :tokenHash) = generateEnrolToken();
      expect(rawToken, isNotEmpty);
      expect(tokenHash, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(sha256Hex(rawToken), tokenHash);
    });
  });
}
