// موديلات استخراج إثباتات الدفع — عقود v3.10 §9-12 (جزء المالية G14).
// منقولة حرفيًا من src/features/payment-proofs/extract.ts في الويب:
// نتيجة الاستخراج اقتراح يُعرض للتأكيد — لا يُحفظ صامتًا أبدًا،
// والعميل لا يقرأ الصورة بنفسه إطلاقًا (لا OCR في العميل).
import 'package:mister/features/finance/domain/models/payment.dart';

/// ثقة القراءة كما ترجع من الدالة — أي قيمة أخرى تُصفّى إلى low.
enum ExtractionConfidence { high, medium, low }

/// القيم المقروءة من لقطة الإثبات — كل حقل قد يكون null (لا تخمين).
class ReceiptExtraction {
  const ReceiptExtraction({
    required this.amount,
    required this.paidOn,
    required this.method,
    required this.confidence,
  });

  /// مبلغ موجب مقروّب لقرشين، أو null.
  final double? amount;

  /// تاريخ الدفع 'YYYY-MM-DD' أو null.
  final String? paidOn;

  /// طريقة مقترحة من القائمة المغلقة أو null.
  final PaymentMethod? method;
  final ExtractionConfidence confidence;

  /// هل رجعت أي قيمة قابلة للاستخدام؟ (حالة «لا شيء واضح» في الواجهة).
  bool get isEmpty => amount == null && paidOn == null && method == null;
}

/// مقارنة المستخرَج بالمدّعى — من `matches_declared` في رد الدالة.
class ExtractComparison {
  const ExtractComparison({required this.amountMatch, required this.methodMatch});

  final bool? amountMatch;
  final bool? methodMatch;
}

/// مصير طلب استخراج واحد — اتحاد رباعي لا يرمي أبدًا (v3.10):
/// فشل المساعدة لا يكسر شاشة المراجعة المالية أبدًا.
sealed class ExtractRequestResult {
  const ExtractRequestResult();
}

/// الدالة رجعت قيمًا مقروءة + مقارنتها بالمدّعى.
class ExtractOk extends ExtractRequestResult {
  const ExtractOk({required this.extraction, required this.comparison});

  final ReceiptExtraction extraction;
  final ExtractComparison comparison;
}

/// الدالة غير منشورة على المنصة أو مفتاح إيقافها مقفول — الحالة
/// الحية الصادقة اليوم (الدالة غير منشورة أصلًا): حالة مصممة لا خطأ.
class ExtractUnavailable extends ExtractRequestResult {
  const ExtractUnavailable();
}

/// لا مفتاح BYOK مضبوط للمدرس (422 من الدالة).
class ExtractNoKey extends ExtractRequestResult {
  const ExtractNoKey();
}

/// أي فشل آخر (مزود/إثبات اتراجع/شكل رد شاذ).
class ExtractFailed extends ExtractRequestResult {
  const ExtractFailed();
}

const _methodIds = ['cash', 'vodafone_cash', 'instapay', 'bank_transfer'];
final _paidOnRe = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// تصفية دفاعية لرد الدالة — `sanitizeExtraction` في الويب حرفيًا:
/// أي حقل شكله غلط يرجع null بدل ما يمر للمدرس كحقيقة.
ReceiptExtraction sanitizeExtraction(Object? raw) {
  double? amount;
  String? paidOn;
  PaymentMethod? method;
  var confidence = ExtractionConfidence.low;
  if (raw is Map) {
    final rawAmount = raw['amount'];
    if (rawAmount is num && rawAmount.isFinite && rawAmount > 0) {
      amount = (rawAmount * 100).round() / 100;
    }
    final rawPaidOn = raw['paid_on'];
    if (rawPaidOn is String && _paidOnRe.hasMatch(rawPaidOn)) {
      paidOn = rawPaidOn;
    }
    final rawMethod = raw['method'];
    if (rawMethod is String && _methodIds.contains(rawMethod)) {
      method = paymentMethodFromDb(rawMethod);
    }
    confidence = switch (raw['confidence']) {
      'high' => ExtractionConfidence.high,
      'medium' => ExtractionConfidence.medium,
      _ => ExtractionConfidence.low,
    };
  }
  return ReceiptExtraction(
    amount: amount,
    paidOn: paidOn,
    method: method,
    confidence: confidence,
  );
}

/// `sanitizeComparison` في الويب حرفيًا.
ExtractComparison sanitizeComparison(Object? raw) {
  if (raw is! Map) {
    return const ExtractComparison(amountMatch: null, methodMatch: null);
  }
  return ExtractComparison(
    amountMatch: raw['amount_match'] is bool ? raw['amount_match'] as bool : null,
    methodMatch: raw['method_match'] is bool ? raw['method_match'] as bool : null,
  );
}

/// هل الرد بمظروف أخطائنا الموحد `{error:{http_code: number}}`؟
/// يميّز رد دالتنا من رد المنصة نفسها (دالة غير موجودة = 404 بلا مظروفنا).
bool hasOurErrorEnvelope(Object? data) {
  if (data is! Map) return false;
  final error = data['error'];
  return error is Map && error['http_code'] is num;
}
