import 'package:flutter_test/flutter_test.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/data/profile_validators.dart';

/// اختبارات F3-T5 — الدوال النقية — مرآة حالات
/// `src/features/profile/api.test.ts` + تحضير F3-T4 §15.7.
void main() {
  group('isValidProfileSlug — سلاج 0074 (3..40، شرطات)', () {
    test('صالح', () {
      expect(isValidProfileSlug('mr-ahmed'), isTrue);
      expect(isValidProfileSlug('abc'), isTrue);
      expect(isValidProfileSlug('a' * 40), isTrue);
    });
    test('مرفوض: قصير/طويل/كبير/شرطة سفلية/شرطة طرفية', () {
      expect(isValidProfileSlug('ab'), isFalse);
      expect(isValidProfileSlug('a' * 41), isFalse);
      expect(isValidProfileSlug('Mr-Ahmed'), isFalse);
      expect(isValidProfileSlug('mr_ahmed'), isFalse);
      expect(isValidProfileSlug('mr-ahmed-'), isFalse);
      expect(isValidProfileSlug('-mr-ahmed'), isFalse);
      expect(isValidProfileSlug(''), isFalse);
    });
  });

  group('normalizeProfileSlug — مرآة الويب حرفيًا', () {
    test('مسافات وشرطة سفلية', () {
      expect(normalizeProfileSlug(' Mr Ahmed_Math '), 'mr-ahmed-math');
    });
    test('شرطات متكررة وطرفية تُضغط', () {
      expect(normalizeProfileSlug('---mr--ahmed---'), 'mr-ahmed');
    });
  });

  group('isSafeImageUrl / isValidCoverUrl — MR-D52', () {
    test('http/https بنطاق صالح', () {
      expect(isSafeImageUrl('https://example.com/cover.jpg'), isTrue);
      expect(isSafeImageUrl('http://cdn.example.co/x.png'), isTrue);
    });
    test('مرفوض: ftp / بلا نقطة / مسافات / null / فارغ', () {
      expect(isSafeImageUrl('ftp://example.com/x.jpg'), isFalse);
      expect(isSafeImageUrl('https://localhost/x.jpg'), isFalse);
      expect(isSafeImageUrl('https://exa mple.com/x.jpg'), isFalse);
      expect(isSafeImageUrl(null), isFalse);
      expect(isSafeImageUrl(''), isFalse);
    });
    test('سقف الطول: محتوى 1000 / غلاف 500', () {
      final longHost = 'https://${'a' * 990}.com/x.jpg';
      expect(isValidExternalUrl(longHost), isFalse);
      final coverOk = 'https://example.com/${'a' * 470}.jpg';
      expect(coverOk.length, lessThanOrEqualTo(500));
      expect(isValidCoverUrl(coverOk), isTrue);
      final coverLong = 'https://example.com/${'a' * 480}.jpg';
      expect(coverLong.length, greaterThan(500));
      expect(isValidCoverUrl(coverLong), isFalse);
    });
  });

  group('validateContentInput — يرجع مفتاح ARB', () {
    const noBody = ContentInput(
      kind: ProfileContentKind.article,
      title: 'ت',
      description: null,
      body: null,
      externalUrl: null,
      isPublished: false,
    );
    test('عنوان فارغ أولًا', () {
      expect(
        validateContentInput(
          const ContentInput(
            kind: ProfileContentKind.article,
            title: '  ',
            description: null,
            body: null,
            externalUrl: null,
            isPublished: false,
          ),
        ),
        'profile_err_title_required',
      );
    });
    test('عنوان أطول من 160', () {
      expect(
        validateContentInput(
          ContentInput(
            kind: ProfileContentKind.article,
            title: 'x' * 161,
            description: null,
            body: 'نص',
            externalUrl: null,
            isPublished: false,
          ),
        ),
        'profile_err_title_required',
      );
    });
    test('مقال بلا نص', () {
      expect(validateContentInput(noBody), 'profile_err_body_required');
    });
    test('غير مقال بلا رابط', () {
      expect(
        validateContentInput(
          const ContentInput(
            kind: ProfileContentKind.course,
            title: 'ت',
            description: null,
            body: null,
            externalUrl: null,
            isPublished: false,
          ),
        ),
        'profile_err_url_invalid',
      );
    });
    test('صالح: مقال بنص / كورس برابط', () {
      expect(
        validateContentInput(
          const ContentInput(
            kind: ProfileContentKind.article,
            title: 'ت',
            description: null,
            body: 'نص',
            externalUrl: null,
            isPublished: false,
          ),
        ),
        isNull,
      );
      expect(
        validateContentInput(
          const ContentInput(
            kind: ProfileContentKind.course,
            title: 'ت',
            description: null,
            body: null,
            externalUrl: 'https://example.com/c.mp4',
            isPublished: false,
          ),
        ),
        isNull,
      );
    });
  });

  group('validatePostInput — عنوان ونص معًا', () {
    test('عنوان فارغ', () {
      expect(
        validatePostInput(const PostInput(title: ' ', body: 'نص', isPublished: false)),
        'profile_err_title_required',
      );
    });
    test('نص فارغ', () {
      expect(
        validatePostInput(const PostInput(title: 'عنوان', body: '  ', isPublished: false)),
        'profile_err_body_required',
      );
    });
    test('صالح', () {
      expect(validatePostInput(const PostInput(title: 'عنوان', body: 'نص', isPublished: false)), isNull);
    });
  });

  group('isProfileSchemaMissing — كاشف غياب السكيما', () {
    test('PGRST205 / 42P01 = غائب', () {
      expect(
        isProfileSchemaMissing(code: 'PGRST205'),
        isTrue,
      );
      expect(
        isProfileSchemaMissing(code: '42P01'),
        isTrue,
      );
    });
    test('PGRST202 / 42883 = دالة غائبة ⇒ غياب سكيما', () {
      // الدالة الغائبة تعني المخطط غير جاهز (مرآة `fromPostgresCode`:
      // PGRST202 ⇒ `common_schema_missing`) — لا مسار قديم هنا.
      expect(
        isProfileSchemaMissing(code: 'PGRST202'),
        isTrue,
      );
      expect(
        isProfileSchemaMissing(code: '42883'),
        isTrue,
      );
    });
    test('شبكة (بلا كود/رسالة) = ليس غياب سكيما', () {
      expect(
        isProfileSchemaMissing(),
        isFalse,
      );
    });
  });

  group('قواعد الاسم 0085 — handle', () {
    test('صالح', () {
      expect(isValidHandle('me_tagryby'), isTrue);
      expect(isValidHandle('a.b'), isTrue);
      expect(isValidHandle('a_b'), isTrue);
      expect(isValidHandle('abc'), isTrue);
    });
    test('مرفوض: قصير/طويل/كبير/نقطتان/طرف غير أبجدي', () {
      expect(isValidHandle('ab'), isFalse);
      expect(isValidHandle('a' * 31), isFalse);
      expect(isValidHandle('Mr.Ahmed'), isFalse);
      expect(isValidHandle('a..b'), isFalse);
      expect(isValidHandle('-ab'), isFalse);
      expect(isValidHandle('ab-'), isFalse);
      expect(isValidHandle('.ab'), isFalse);
    });
    test('محجوزات', () {
      expect(isReservedHandle('mister'), isTrue);
      expect(isReservedHandle('support'), isTrue);
      expect(isReservedHandle('admin'), isTrue);
      expect(isReservedHandle('me_tagryby'), isFalse);
    });
    test('تطبيع الإدخال: قصّ + صغير فقط (MR-D42)', () {
      expect(normalizeHandleInput(' Me_Tagryby '), 'me_tagryby');
      expect(normalizeHandleInput('A..B'), 'a..b');
    });
    test('slugifyHandleBase: شرطات سفلية + سقف 30', () {
      expect(slugifyHandleBase('Mr Ahmed Math'), 'mr_ahmed_math');
      expect(slugifyHandleBase('أحمد'), '');
      expect(slugifyHandleBase('a' * 40).length, 30);
    });
    test('suggestHandles: البريد أولًا ثم لواحق رقمية، بحد 4', () {
      final out = suggestHandles('أحمد علي', 'ahmed.ali@example.com');
      expect(out, ['ahmed.ali', 'ahmed.ali2', 'ahmed.ali3']);
    });
  });

  group('parseHandleAvailability — محلّل صارم', () {
    test('صف صالح', () {
      final parsed = parseHandleAvailability({
        'available': true,
        'reason': 'ok',
        'handle': 'me_tagryby',
      });
      expect(parsed, isNotNull);
      expect(parsed!.reason, HandleAvailabilityReason.ok);
      expect(isAvailableReason(parsed.reason), isTrue);
    });
    test('أسباب own_* متاحة أيضًا', () {
      for (final reason in ['own_current', 'own_released']) {
        final parsed = parseHandleAvailability({
          'available': true,
          'reason': reason,
          'handle': 'x',
        });
        expect(isAvailableReason(parsed!.reason), isTrue, reason: reason);
      }
    });
    test('تشوّه ⇒ null', () {
      expect(
        parseHandleAvailability({'available': true, 'handle': 'x'}),
        isNull,
      );
      expect(
        parseHandleAvailability({
          'available': 'yes',
          'reason': 'ok',
          'handle': 'x',
        }),
        isNull,
      );
      expect(
        parseHandleAvailability({
          'available': true,
          'reason': 'nope',
          'handle': 'x',
        }),
        isNull,
      );
    });
  });

  // ملحوظة: دالة `handleErrorArbKey` حُذفت مع التكييف على #173 —
  // رفض الادعاء الخادمي ينهار لـ`profile_err_save_generic` وقت
  // الادعاء داخل `HandleServiceImpl`، والفحص المسبق يعطي السبب
  // المحدد؛ فلا تعيين رسائل في طبقة الواجهة بعد الآن.

  test('buildPublicProfileUrl — نفس قاعدة الويب', () {
    // الأصل هنا قيمة اختبارية عشوائية — أصل الديمو الموثّق
    // (أصل الإنتاج غير موثّق — بلا قيمة مثبّتة في الكود).
    expect(
      buildPublicProfileUrl(
        'https://teacher-app-prod.pages.dev',
        'me_tagryby',
      ),
      'https://teacher-app-prod.pages.dev/t/me_tagryby',
    );
  });
}
