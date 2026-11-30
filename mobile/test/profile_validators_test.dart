import 'package:flutter_test/flutter_test.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/data/profile_validators.dart';

/// تحققات الملف العام الخالصة — عقود v3.3 §9-3 (F3-T4).
/// مرآة حالات اختبار الويب: `src/lib/handle.test.ts` +
/// `src/lib/imageUrl.test.ts` + قواعد `src/features/profile/api.ts`.
void main() {
  group('isValidHandle — صيغة الاسم (مرآة قيد 0085)', () {
    test('يقبل أسماء لاتينية بأرقام وشرطة سفلية ونقطة', () {
      expect(isValidHandle('ahmed.math'), isTrue);
      expect(isValidHandle('mr_ahmed2'), isTrue);
      expect(isValidHandle('a_b.c'), isTrue);
      expect(isValidHandle('a1b'), isTrue);
    });

    test('يرفض القصير والطويل', () {
      expect(isValidHandle('ab'), isFalse);
      expect(isValidHandle('a' * 31), isFalse);
      expect(isValidHandle('a' * 30), isTrue);
    });

    test('يرفض البداية/النهاية بنقطة أو شرطة سفلية', () {
      expect(isValidHandle('.ahmed'), isFalse);
      expect(isValidHandle('ahmed.'), isFalse);
      expect(isValidHandle('_ahmed'), isFalse);
      expect(isValidHandle('ahmed_'), isFalse);
    });

    test('يرفض النقطتين المتتاليتين والحروف الكبيرة والشرطة والمسافات', () {
      expect(isValidHandle('ah..med'), isFalse);
      expect(isValidHandle('Ahmed'), isFalse);
      expect(isValidHandle('ah-med'), isFalse);
      expect(isValidHandle('ah med'), isFalse);
      expect(isValidHandle('أحمد'), isFalse);
    });
  });

  group('normalizeHandleInput', () {
    test('يقصّ ويحوّل لصغير', () {
      expect(normalizeHandleInput('  Ahmed.Math '), 'ahmed.math');
    });
  });

  group('slugifyHandleBase — مرآة handle_slugify الخادمية', () {
    test('يحوّل المسافات والرموز لشرطات سفلية ويضغط التكرارات', () {
      expect(slugifyHandleBase('Ahmed Math!! 2024'), 'ahmed_math_2024');
      expect(slugifyHandleBase('a...b__c'), 'a.b_c');
    });

    test('يقصّ الأطراف من النقاط والشرطات', () {
      expect(slugifyHandleBase('..ahmed..'), 'ahmed');
      expect(slugifyHandleBase('__ahmed__'), 'ahmed');
    });

    test('الاسم العربي الخالص يصير فارغاً (السقوط للبريد/الافتراضي)', () {
      expect(slugifyHandleBase('أحمد محمد'), '');
    });

    test('يحترم سقف 30 حرفاً بقصّ طرفي نظيف', () {
      expect(slugifyHandleBase('a' * 40), hasLength(30));
      final dotted = slugifyHandleBase('${'a' * 29}.bcdef');
      expect(dotted.length, lessThanOrEqualTo(30));
      expect(dotted.endsWith('.'), isFalse);
    });
  });

  group('suggestHandles — اقتراحات من البريد والاسم', () {
    test('يبدأ بالجزء المحلي من البريد ثم لواحقه', () {
      final out = suggestHandles('أحمد', 'ahmed.math@school.com');
      expect(out.first, 'ahmed.math');
      expect(out, contains('ahmed.math2'));
    });

    test('يسقط للاسم اللاتيني عند غياب بريد صالح', () {
      expect(suggestHandles('Sara Adel', '').first, 'sara_adel');
    });

    test('لا يقترح كلمة محجوزة أبداً — يقترح لاحقتها الرقمية', () {
      final out = suggestHandles('', 'admin@school.com');
      expect(out, isNot(contains('admin')));
      expect(out.first, 'admin2');
      expect(out.every((h) => !reservedHandles.contains(h)), isTrue);
    });

    test('بلا أي مصدر: افتراضي غير محجوز (teacher محجوزة فيُقترح teacher2)',
        () {
      final out = suggestHandles('أحمد', '');
      expect(out, isNotEmpty);
      expect(
        out.every((h) => isValidHandle(h) && !isReservedHandle(h)),
        isTrue,
      );
    });

    test('بلا تكرار وبحد أقصى 4', () {
      final out = suggestHandles('omar', 'omar@x.com');
      expect(out.toSet().length, out.length);
      expect(out.length, lessThanOrEqualTo(4));
    });
  });

  group('emailLocalPart + isReservedHandle + isAvailableReason', () {
    test('يستخرج الجزء المحلي', () {
      expect(emailLocalPart('a.b@c.d'), 'a.b');
      expect(emailLocalPart(''), '');
    });

    test('يكشف المحجوز بلا حساسية بعد التطبيع', () {
      expect(isReservedHandle('admin'), isTrue);
      expect(isReservedHandle('mister'), isTrue);
      expect(isReservedHandle('ahmed'), isFalse);
    });

    test('أسباب الإتاحة القابلة للأخذ: ok وown_current وown_released فقط', () {
      expect(isAvailableReason(HandleAvailabilityReason.ok), isTrue);
      expect(isAvailableReason(HandleAvailabilityReason.ownCurrent), isTrue);
      expect(isAvailableReason(HandleAvailabilityReason.ownReleased), isTrue);
      expect(isAvailableReason(HandleAvailabilityReason.taken), isFalse);
      expect(isAvailableReason(HandleAvailabilityReason.reserved), isFalse);
      expect(isAvailableReason(HandleAvailabilityReason.invalid), isFalse);
    });

    test('قائمة المحجوزات 88 كلمة كما في بذرة 0085', () {
      expect(reservedHandles.length, 88);
    });
  });

  group('السلاج القديم (0074)', () {
    test('isValidProfileSlug — القاعدة حرفيًا', () {
      expect(isValidProfileSlug('ahmed-math'), isTrue);
      expect(isValidProfileSlug('a1b'), isTrue);
      expect(isValidProfileSlug('ah'), isFalse);
      expect(isValidProfileSlug('a' * 41), isFalse);
      expect(isValidProfileSlug('ahmed_math'), isFalse);
      expect(isValidProfileSlug('Ahmed'), isFalse);
      expect(isValidProfileSlug('-ahmed'), isFalse);
      expect(isValidProfileSlug('ahmed-'), isFalse);
    });

    test('normalizeProfileSlug — صغير + مسافات لشرطات + نزع غير المسموح', () {
      expect(normalizeProfileSlug('  Ahmed Math_X '), 'ahmed-math-x');
      expect(normalizeProfileSlug('أحمد'), '');
    });
  });

  group('isSafeImageUrl — روابط الصور (MR-D52)', () {
    test('يقبل رابط https كاملاً بنطاق حقيقي', () {
      expect(isSafeImageUrl('https://example.com/avatar.png'), isTrue);
      expect(
        isSafeImageUrl('https://cdn.example.com/a/b.jpg?x=1#y'),
        isTrue,
      );
    });

    test('يقبل رابط http كاملاً', () {
      expect(isSafeImageUrl('http://example.com/avatar.png'), isTrue);
    });

    test('يقبل المخطط بأحرف كبيرة ويقلّم الفراغات الطرفية', () {
      expect(isSafeImageUrl('HTTPS://EXAMPLE.COM/a.png'), isTrue);
      expect(isSafeImageUrl('  https://example.com/a.png  '), isTrue);
    });

    test('يرفض مخطط javascript: (عيب MR-D52)', () {
      expect(isSafeImageUrl('javascript:alert(1)'), isFalse);
      expect(isSafeImageUrl('JaVaScRiPt:alert(1)'), isFalse);
      expect(isSafeImageUrl('javascript:alert(1) '), isFalse);
    });

    test('يرفض مخططات data: وvbscript: وfile:', () {
      expect(isSafeImageUrl('data:image/png;base64,AAAA'), isFalse);
      expect(isSafeImageUrl('vbscript:msgbox(1)'), isFalse);
      expect(isSafeImageUrl('file:///etc/passwd'), isFalse);
    });

    test('يرفض الروابط النسبية ونسبية-المخطط', () {
      expect(isSafeImageUrl('/avatars/a.png'), isFalse);
      expect(isSafeImageUrl('avatars/a.png'), isFalse);
      expect(isSafeImageUrl('//example.com/a.png'), isFalse);
    });

    test('يرفض القيم الفارغة والغائبة والمضيف بلا نقطة', () {
      expect(isSafeImageUrl(''), isFalse);
      expect(isSafeImageUrl('   '), isFalse);
      expect(isSafeImageUrl(null), isFalse);
      expect(isSafeImageUrl(123), isFalse);
      expect(isSafeImageUrl('https://localhost/x'), isFalse);
      expect(isSafeImageUrl('https://example'), isFalse);
    });

    test('يرفض الروابط الطويلة جداً أو ذات الفراغات الداخلية', () {
      expect(isSafeImageUrl('https://example.com/${'a' * 1000}'), isFalse);
      expect(isSafeImageUrl('https://exa mple.com/a.png'), isFalse);
      expect(isSafeImageUrl('ftp://example.com/a.png'), isFalse);
    });
  });

  group('safeImageUrl', () {
    test('يرجع الرابط المقلّم عندما يكون آمناً', () {
      expect(
        safeImageUrl('  https://example.com/a.png '),
        'https://example.com/a.png',
      );
    });

    test('يرجع null لأي قيمة غير آمنة أو غائبة', () {
      expect(safeImageUrl('javascript:alert(1)'), isNull);
      expect(safeImageUrl('data:image/png;base64,AAAA'), isNull);
      expect(safeImageUrl(''), isNull);
      expect(safeImageUrl(null), isNull);
    });
  });

  group('isValidCoverUrl', () {
    test('سقف 500 حرف + قاعدة الروابط الآمنة', () {
      expect(isValidCoverUrl('https://example.com/cover.png'), isTrue);
      expect(isValidCoverUrl('https://example.com/${'a' * 490}'), isFalse);
      expect(isValidCoverUrl('javascript:alert(1)'), isFalse);
    });
  });

  group('validateContentInput — مرآة قيد المخطط', () {
    test('عنوان فارغ أو أطول من 160 ⇒ title_required', () {
      const blankTitle = ContentInput(
        kind: ProfileContentKind.book,
        title: '  ',
        externalUrl: 'https://example.com/b.pdf',
        isPublished: true,
      );
      expect(validateContentInput(blankTitle), 'profile_err_title_required');
      final longTitle = ContentInput(
        kind: ProfileContentKind.book,
        title: 'x' * 161,
        externalUrl: 'https://example.com/b.pdf',
        isPublished: true,
      );
      expect(validateContentInput(longTitle), 'profile_err_title_required');
    });

    test('مقال بلا نص ⇒ body_required؛ ومقال بنص ⇒ null', () {
      const noBody = ContentInput(
        kind: ProfileContentKind.article,
        title: 'مقال',
        body: '   ',
        isPublished: true,
      );
      expect(validateContentInput(noBody), 'profile_err_body_required');
      const withBody = ContentInput(
        kind: ProfileContentKind.article,
        title: 'مقال',
        body: 'نص المقال',
        isPublished: true,
      );
      expect(validateContentInput(withBody), isNull);
    });

    test('غير المقال بلا رابط صالح ⇒ url_invalid؛ وبرابط صالح ⇒ null', () {
      const noUrl = ContentInput(
        kind: ProfileContentKind.book,
        title: 'كتاب',
        externalUrl: null,
        isPublished: true,
      );
      expect(validateContentInput(noUrl), 'profile_err_url_invalid');
      const badUrl = ContentInput(
        kind: ProfileContentKind.course,
        title: 'دورة',
        externalUrl: 'javascript:alert(1)',
        isPublished: true,
      );
      expect(validateContentInput(badUrl), 'profile_err_url_invalid');
      const goodUrl = ContentInput(
        kind: ProfileContentKind.playlist,
        title: 'قائمة',
        externalUrl: 'https://example.com/list',
        isPublished: false,
      );
      expect(validateContentInput(goodUrl), isNull);
    });
  });

  group('validatePostInput — مرآة save() في ProfilePostsPage', () {
    test('عنوان فارغ ⇒ title_required ثم نص فارغ ⇒ body_required', () {
      const blankTitle = PostInput(
        title: ' ',
        body: 'نص',
        isPublished: true,
      );
      expect(validatePostInput(blankTitle), 'profile_err_title_required');
      const blankBody = PostInput(
        title: 'عنوان',
        body: '  ',
        isPublished: true,
      );
      expect(validatePostInput(blankBody), 'profile_err_body_required');
      const valid = PostInput(
        title: 'عنوان',
        body: 'نص',
        isPublished: false,
      );
      expect(validatePostInput(valid), isNull);
    });
  });

  group('parseHandleAvailability — محلّل صارم', () {
    test('يقبل حمولة سليمة ويرفض أي تشوّه بـ null', () {
      final ok = parseHandleAvailability({
        'available': true,
        'reason': 'ok',
        'handle': 'ahmed.math',
      });
      expect(ok, isNotNull);
      expect(ok!.available, isTrue);
      expect(ok.reason, HandleAvailabilityReason.ok);
      expect(ok.handle, 'ahmed.math');
      expect(parseHandleAvailability(null), isNull);
      expect(parseHandleAvailability('x'), isNull);
      expect(parseHandleAvailability({'reason': 'ok', 'handle': 'a'}), isNull);
      expect(
        parseHandleAvailability({
          'available': true,
          'reason': 'bogus',
          'handle': 'a',
        }),
        isNull,
      );
      expect(
        parseHandleAvailability({
          'available': true,
          'reason': 'ok',
          'handle': 7,
        }),
        isNull,
      );
    });
  });

  group('isProfileSchemaMissing — كاشف غياب المخطط حرفيًا', () {
    test('أكواد الغياب ⇒ true', () {
      expect(isProfileSchemaMissing(code: 'PGRST205'), isTrue);
      expect(isProfileSchemaMissing(code: '42P01'), isTrue);
      expect(isProfileSchemaMissing(code: '42883'), isTrue);
      expect(isProfileSchemaMissing(code: 'PGRST202'), isTrue);
    });

    test('رسالة «does not exist» أو «schema cache» مع teacher_profile ⇒ true',
        () {
      expect(
        isProfileSchemaMissing(
          message: 'relation "teacher_profiles" does not exist',
        ),
        isTrue,
      );
      expect(
        isProfileSchemaMissing(
          message:
              'could not find the table "public.teacher_profiles" in the schema cache',
        ),
        isTrue,
      );
      expect(
        isProfileSchemaMissing(message: 'function foo does not exist'),
        isTrue,
      );
    });

    test('غير ذلك ⇒ false', () {
      expect(isProfileSchemaMissing(), isFalse);
      expect(isProfileSchemaMissing(code: '23505'), isFalse);
      expect(isProfileSchemaMissing(message: 'something else'), isFalse);
      expect(
        isProfileSchemaMissing(message: 'schema cache'),
        isFalse,
      );
    });
  });

  group('buildPublicProfileUrl + nextSessionFromDays', () {
    test('رابط عام كامل لسلاج معطى', () {
      expect(
        buildPublicProfileUrl('https://app.example.com', 'ahmed.math'),
        'https://app.example.com/t/ahmed.math',
      );
    });

    test('الحصة الجاية: نفس اليوم قبل وقتها', () {
      // 2026-11-30 اثنين (getDay=1) — الساعة 08:00 قبل 09:30.
      final next = nextSessionFromDays(
        [1],
        '09:30',
        DateTime(2026, 11, 30, 8, 0),
      );
      expect(next, isNotNull);
      expect(next!.date, '2026-11-30');
      expect(next.time, '09:30');
    });

    test('حصة اليوم الفائتة ⇒ التكرار بعد أسبوع', () {
      final next = nextSessionFromDays(
        [1],
        '09:30',
        DateTime(2026, 11, 30, 10, 0),
      );
      expect(next, isNotNull);
      expect(next!.date, '2026-12-07');
    });

    test('يوم غير مطابق ⇒ أقرب يوم مطابق', () {
      // الاثنين 2026-11-30 + يوم الأربعاء (3) ⇒ 2026-12-02.
      final next = nextSessionFromDays(
        [3],
        '09:30',
        DateTime(2026, 11, 30, 8, 0),
      );
      expect(next, isNotNull);
      expect(next!.date, '2026-12-02');
    });

    test('بلا أيام أو وقت فاسد ⇒ null', () {
      expect(
        nextSessionFromDays([], '09:30', DateTime(2026, 11, 30, 8, 0)),
        isNull,
      );
      expect(
        nextSessionFromDays([1], 'abc', DateTime(2026, 11, 30, 8, 0)),
        isNull,
      );
    });
  });
}
