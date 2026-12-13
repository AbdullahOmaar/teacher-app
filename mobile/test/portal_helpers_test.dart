// اختبارات الدوال النقية للبوابات — عقود v2.1 §8-5.
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/features/portal/domain/models/exam.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/features/portal/domain/portal_helpers.dart';

void main() {
  test('Student content shares the published course parser', () {
    final content = StudentPortalContent.fromJson({
      'courses': [
        {
          'id': 'course-1',
          'title': 'Course',
          'external_url': 'https://example.com/course',
          'lessons': [
            {'id': 'bad', 'title': 'Incomplete', 'lesson_kind': 'video'},
            {
              'id': 'ok',
              'title': 'Article',
              'lesson_kind': 'article',
              'body': 'Text',
            },
          ],
        },
        {'id': 'bad-course', 'title': 'Incomplete'},
      ],
    });
    expect(content.courses.single.lessons.single.title, 'Article');
    expect(content.playlists, isEmpty);
    expect(StudentPortalContent.fromJson(null).isEmpty, isTrue);
  });

  group('portalPasswordProblem', () {
    test('short/long/ok', () {
      expect(portalPasswordProblem('12345'), PortalPasswordProblem.tooShort);
      expect(
        portalPasswordProblem('x' * 73),
        PortalPasswordProblem.tooLong,
      );
      expect(portalPasswordProblem('123456'), isNull);
      expect(portalPasswordProblem('x' * 72), isNull);
    });
  });

  group('normalizePhoneDigits', () {
    test('0020/20 prefix → 0', () {
      expect(normalizePhoneDigits('00201012345678'), '01012345678');
      expect(normalizePhoneDigits('201012345678'), '01012345678');
      expect(normalizePhoneDigits('010 1234 5678'), '01012345678');
      expect(normalizePhoneDigits('+201012345678'), '01012345678');
    });
  });

  test('normalizeStudentCode trims and uppercases', () {
    expect(normalizeStudentCode('  st-001 '), 'ST-001');
  });

  group('clampTtlDays', () {
    test('null/non-finite → 30; clamps 1..365', () {
      expect(clampTtlDays(null), 30);
      expect(clampTtlDays(''), 30);
      expect(clampTtlDays(0), 1);
      expect(clampTtlDays(400), 365);
      expect(clampTtlDays(7), 7);
      expect(clampTtlDays(30.9), 30);
    });
  });

  group('tokenStatusOf', () {
    test('revoked first, then expired, then active', () {
      final now = DateTime.utc(2026, 11, 29);
      expect(
        tokenStatusOf(
          revokedAt: '2026-11-28',
          expiresAt: DateTime.utc(2026, 12, 29),
          now: now,
        ),
        TokenStatus.revoked,
      );
      expect(
        tokenStatusOf(
          revokedAt: null,
          expiresAt: DateTime.utc(2026, 11, 28),
          now: now,
        ),
        TokenStatus.expired,
      );
      expect(
        tokenStatusOf(
          revokedAt: null,
          expiresAt: DateTime.utc(2026, 12, 29),
          now: now,
        ),
        TokenStatus.active,
      );
    });
  });

  test('normalizeSections: only explicit false hides', () {
    final result = normalizeSections(
      GuardianSectionKey.values,
      {GuardianSectionKey.money: false},
    );
    expect(result[GuardianSectionKey.money], isFalse);
    expect(result[GuardianSectionKey.notes], isTrue);
    expect(
      normalizeSections(GuardianSectionKey.values, null).values.every((v) => v),
      isTrue,
    );
  });

  test('portalMoneyState: due > paid > none', () {
    expect(
      portalMoneyState(balance: 100, hasInvoices: true),
      PortalMoneyState.due,
    );
    expect(
      portalMoneyState(balance: 0, hasInvoices: true),
      PortalMoneyState.paid,
    );
    expect(
      portalMoneyState(balance: 0, hasInvoices: false),
      PortalMoneyState.none,
    );
  });

  group('generateRawToken + sha256Hex', () {
    test('32 bytes base64url, unique, 43 chars', () {
      final a = generateRawToken();
      final b = generateRawToken();
      expect(a.length, 43);
      expect(RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(a), isTrue);
      expect(a, isNot(b));
    });

    test('sha256Hex known vectors', () {
      expect(
        sha256Hex(''),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
      expect(
        sha256Hex('abc'),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
    });
  });

  test('link builders', () {
    const origin = 'https://example.invalid';
    expect(
      buildPortalLink(origin, 'st-1', 'tok'),
      '$origin/portal?student=st-1&t=tok',
    );
    expect(
      buildStudentPortalLink(origin, 'tok'),
      '$origin/student-portal?t=tok',
    );
    expect(buildExamLink(origin, 'tok'), '$origin/exam?t=tok');
  });

  group('OnlineExamInput.validate', () {
    test('max_attempts/duration/window', () {
      expect(
        const OnlineExamInput(maxAttempts: 0).validate(),
        'exams_api_error_max_attempts',
      );
      expect(
        const OnlineExamInput(durationMinutes: 0).validate(),
        'exams_api_error_duration',
      );
      expect(
        const OnlineExamInput(
          startsAt: '2026-11-29T16:00:00Z',
          endsAt: '2026-11-29T15:00:00Z',
        ).validate(),
        'exams_api_error_window_order',
      );
      expect(
        const OnlineExamInput(
          maxAttempts: 2,
          durationMinutes: 30,
          startsAt: '2026-11-29T15:00:00Z',
          endsAt: '2026-11-29T16:00:00Z',
        ).validate(),
        isNull,
      );
    });
  });

  group('ClaimOutcome.resolve', () {
    test('session when token present, legacy otherwise', () {
      final session = ClaimOutcome.resolve({
        'username': 'g',
        'session_token': 'tok',
        'account_id': 'a-1',
      });
      expect(session.kind, ClaimKind.session);
      expect(session.sessionToken, 'tok');
      expect(
        ClaimOutcome.resolve({'username': 'g'}).kind,
        ClaimKind.legacy,
      );
      expect(
        ClaimOutcome.resolve({'username': 'g', 'session_token': ''}).kind,
        ClaimKind.legacy,
      );
    });
  });

  test('PortalAccessSettings defaults: missing row = all visible, ttl 30', () {
    final settings = PortalAccessSettings.fromRow(null);
    expect(settings.ttlDays, 30);
    expect(settings.guardian.values.every((v) => v), isTrue);
    expect(settings.student.values.every((v) => v), isTrue);
    final hidden = PortalAccessSettings.fromRow({
      'portal_link_ttl_days': 7,
      'portal_guardian_show_money': false,
    });
    expect(hidden.ttlDays, 7);
    expect(hidden.guardian[GuardianSectionKey.money], isFalse);
    expect(hidden.guardian[GuardianSectionKey.notes], isTrue);
  });
}
