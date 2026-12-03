import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/phone/egyptian_phone.dart';

/// قاعدة تطبيع الموبايل المصري — مرآة اختبارات الويب حرفيًا
/// (`portal/accounts.test.ts` لحالات الصيغة المحلية + سلوك
/// `lib/phone.ts` للتخزين والتحقق). أي انحراف هنا عن الويب يعني
/// بيانات بصيغ لا يطابقها الطرف الآخر (PAR-03 / عائلة MR-D44).
void main() {
  group('toLatinDigits', () {
    test('يحوّل المشرقية والممتدة ويترك الباقي', () {
      expect(toLatinDigits('٠١٢٣٤٥٦٧٨٩'), '0123456789');
      expect(toLatinDigits('۰۱۲۳۴۵۶۷۸۹'), '0123456789');
      expect(toLatinDigits('a١b۲c3'), 'a1b2c3');
      expect(toLatinDigits('0113'), '0113');
    });
  });

  group('normalizeEgyptianPhone (E.164)', () {
    test('الصيغة المحلية تمر كما هي للمكافئ الدولي', () {
      expect(normalizeEgyptianPhone('01134309805'), '+201134309805');
    });
    test('يقبل +20 و20 و0020', () {
      expect(normalizeEgyptianPhone('+201134309805'), '+201134309805');
      expect(normalizeEgyptianPhone('201134309805'), '+201134309805');
      expect(normalizeEgyptianPhone('00201134309805'), '+201134309805');
    });
    test('يقبل مسافات وشرطات وأقواسًا', () {
      expect(normalizeEgyptianPhone('0113 430-9805'), '+201134309805');
      expect(normalizeEgyptianPhone('(011) 3430 9805'), '+201134309805');
    });
    test('يقبل الجزء الوطني وحده (10 أرقام تبدأ بـ 1)', () {
      expect(normalizeEgyptianPhone('1134309805'), '+201134309805');
    });
    test('يحوّل الأرقام العربية أولًا (مشرقية وممتدة)', () {
      expect(normalizeEgyptianPhone('٠١١٣٤٣٠٩٨٠٥'), '+201134309805');
      expect(normalizeEgyptianPhone('۰۱۱۳۴۳۰۹۸۰۵'), '+201134309805');
      expect(normalizeEgyptianPhone('١١٣٤٣٠٩٨٠٥'), '+201134309805');
    });
    test('يرفض القصير والفارغ والحروف', () {
      expect(normalizeEgyptianPhone('123'), isNull);
      expect(normalizeEgyptianPhone(''), isNull);
      expect(normalizeEgyptianPhone('0113abc9805'), isNull);
    });
    test('يرفض بادئة غير مصرية (013) وخطًا أرضيًا', () {
      expect(normalizeEgyptianPhone('01334309805'), isNull);
      expect(normalizeEgyptianPhone('0223456789'), isNull);
    });
    test('يقبل البادئات الأربع 010/011/012/015 فقط', () {
      expect(normalizeEgyptianPhone('01034309805'), '+201034309805');
      expect(normalizeEgyptianPhone('01234309805'), '+201234309805');
      expect(normalizeEgyptianPhone('01534309805'), '+201534309805');
      expect(isValidEgyptianMobile('01034309805'), isTrue);
      expect(isValidEgyptianMobile('12345'), isFalse);
    });
  });

  group('normalizeEgyptianLocal (صيغة التخزين الموحدة)', () {
    test('كل صيغ الإدخال تنتهي لـ 01xxxxxxxxx', () {
      expect(normalizeEgyptianLocal('01134309805'), '01134309805');
      expect(normalizeEgyptianLocal('+201134309805'), '01134309805');
      expect(normalizeEgyptianLocal('201134309805'), '01134309805');
      expect(normalizeEgyptianLocal('00201134309805'), '01134309805');
      expect(normalizeEgyptianLocal('0113 430-9805'), '01134309805');
      expect(normalizeEgyptianLocal('1134309805'), '01134309805');
      expect(normalizeEgyptianLocal('٠١١٣٤٣٠٩٨٠٥'), '01134309805');
    });
    test('غير الصالح يعيد null', () {
      expect(normalizeEgyptianLocal('123'), isNull);
      expect(normalizeEgyptianLocal(''), isNull);
    });
  });

  group('normalizeStoredPhone (عند الحفظ)', () {
    test('الفارغ يُترك كما هو — الحقل اختياري', () {
      expect(normalizeStoredPhone(null), isNull);
      expect(normalizeStoredPhone(''), '');
      expect(normalizeStoredPhone('   '), '   ');
    });
    test('الصالح يُخزَّن موحّدًا', () {
      expect(normalizeStoredPhone('+201134309805'), '01134309805');
      expect(normalizeStoredPhone('1134309805'), '01134309805');
    });
    test('غير الصالح يُترك خامًا ليرفضه التحقق لا ليُكتب مشوّهًا', () {
      expect(normalizeStoredPhone('12345'), '12345');
    });
  });

  group('validateEgyptianMobile', () {
    test('يعيد الصيغة الموحدة للصالح وnull لغيره وللفارغ', () {
      expect(validateEgyptianMobile('01134309805'), '01134309805');
      expect(validateEgyptianMobile('+201134309805'), '01134309805');
      expect(validateEgyptianMobile('12345'), isNull);
      expect(validateEgyptianMobile(''), isNull);
    });
  });
}
