// اختبارات F3-T15 — استخراج إثباتات الدفع (عقود v3.10 §9-12):
// التصفية الدفاعية حرفيًا من الويب + خريطة HTTP الرباعية التي
// لا ترمي أبدًا (503/404 بلا مظروف/نقل ⇒ unavailable؛ 422 ⇒ no_key).
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/finance/data/proof_extract_service.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/finance/domain/models/receipt_extraction.dart';

/// خدمة وهمية ضيقة: `invokeFunction` فقط — الباقي noSuchMethod.
class _StubService implements SupabaseService {
  _StubService(this._handler);

  final Future<FunctionInvokeResult> Function(
    String name,
    Map<String, dynamic> body,
  ) _handler;

  String? lastName;
  Map<String, dynamic>? lastBody;

  @override
  Future<FunctionInvokeResult> invokeFunction(
    String name,
    Map<String, dynamic> body,
  ) {
    lastName = name;
    lastBody = body;
    return _handler(name, body);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

ProofExtractService _serviceReturning(int status, Object? data) =>
    ProofExtractServiceImpl(
      _StubService(
        (_, __) async => FunctionInvokeResult(data: data, status: status),
      ),
    );

void main() {
  group('sanitizeExtraction — تصفية الويب حرفيًا', () {
    test('قيم كاملة صالحة تمر كما هي', () {
      final out = sanitizeExtraction({
        'amount': 250.5,
        'paid_on': '2026-11-05',
        'method': 'vodafone_cash',
        'confidence': 'high',
      });
      expect(out.amount, 250.5);
      expect(out.paidOn, '2026-11-05');
      expect(out.method, PaymentMethod.vodafoneCash);
      expect(out.confidence, ExtractionConfidence.high);
      expect(out.isEmpty, isFalse);
    });

    test('مبلغ يُقروّب لقرشين', () {
      final out = sanitizeExtraction({'amount': 100.999});
      expect(out.amount, 101.0);
    });

    test('قيم شاذة تُصفّى إلى null/low بلا رمي', () {
      final out = sanitizeExtraction({
        'amount': -5,
        'paid_on': '05/11/2026',
        'method': 'paypal',
        'confidence': 'sure',
      });
      expect(out.amount, isNull);
      expect(out.paidOn, isNull);
      expect(out.method, isNull);
      expect(out.confidence, ExtractionConfidence.low);
      expect(out.isEmpty, isTrue);
    });

    test('مبلغ صفر/نصي مرفوض، وغير السجل فارغ', () {
      expect(sanitizeExtraction({'amount': 0}).amount, isNull);
      expect(sanitizeExtraction({'amount': '300'}).amount, isNull);
      expect(sanitizeExtraction(null).isEmpty, isTrue);
      expect(sanitizeExtraction('x').isEmpty, isTrue);
    });
  });

  group('sanitizeComparison + hasOurErrorEnvelope', () {
    test('قيم منطقية فقط تمر', () {
      final cmp = sanitizeComparison({
        'amount_match': true,
        'method_match': 'yes',
      });
      expect(cmp.amountMatch, isTrue);
      expect(cmp.methodMatch, isNull);
      expect(sanitizeComparison(null).amountMatch, isNull);
    });

    test('المظروف يُعرَف بـ http_code الرقمي فقط', () {
      expect(
        hasOurErrorEnvelope({
          'error': {'http_code': 422, 'message': 'x'},
        }),
        isTrue,
      );
      expect(hasOurErrorEnvelope({'error': {'code': 'x'}}), isFalse);
      expect(hasOurErrorEnvelope(null), isFalse);
      expect(hasOurErrorEnvelope('not found'), isFalse);
    });
  });

  group('ProofExtractServiceImpl — خريطة HTTP لا ترمي أبدًا', () {
    test('200 بسجل ⇒ ok مصفّى + مقارنة', () async {
      final result = await _serviceReturning(200, {
        'extracted': {
          'amount': 300,
          'paid_on': '2026-11-05',
          'method': 'cash',
          'confidence': 'medium',
        },
        'matches_declared': {'amount_match': false, 'method_match': true},
      }).extract('proof-1');
      final ok = result as ExtractOk;
      expect(ok.extraction.amount, 300);
      expect(ok.extraction.method, PaymentMethod.cash);
      expect(ok.comparison.amountMatch, isFalse);
      expect(ok.comparison.methodMatch, isTrue);
    });

    test('200 بجسم غير سجل ⇒ failed', () async {
      final result = await _serviceReturning(200, 'garbage').extract('p');
      expect(result, isA<ExtractFailed>());
    });

    test('503 ⇒ unavailable (مفتاح الإيقاف)', () async {
      final result = await _serviceReturning(503, null).extract('p');
      expect(result, isA<ExtractUnavailable>());
    });

    test('404 بلا مظروفنا ⇒ unavailable (الدالة غير منشورة)', () async {
      final result = await _serviceReturning(404, 'Not Found').extract('p');
      expect(result, isA<ExtractUnavailable>());
    });

    test('404 بمظروفنا ⇒ failed (رد الدالة نفسها)', () async {
      final result = await _serviceReturning(404, {
        'error': {'http_code': 404, 'message': 'proof already reviewed'},
      }).extract('p');
      expect(result, isA<ExtractFailed>());
    });

    test('422 ⇒ no_key', () async {
      final result = await _serviceReturning(422, {
        'error': {'http_code': 422, 'message': 'no key'},
      }).extract('p');
      expect(result, isA<ExtractNoKey>());
    });

    test('500 ⇒ failed', () async {
      final result = await _serviceReturning(500, null).extract('p');
      expect(result, isA<ExtractFailed>());
    });

    test('فشل النقل (رمي من الخدمة) ⇒ unavailable — لا يرمي أبدًا', () async {
      final service = ProofExtractServiceImpl(
        _StubService((_, __) async => throw AppError.network()),
      );
      final result = await service.extract('p');
      expect(result, isA<ExtractUnavailable>());
    });

    test('يستدعي receipt-extract بـ proof_id حرفيًا', () async {
      final stub = _StubService(
        (_, __) async => const FunctionInvokeResult(data: null, status: 503),
      );
      await ProofExtractServiceImpl(stub).extract('proof-42');
      expect(stub.lastName, 'receipt-extract');
      expect(stub.lastBody, {'proof_id': 'proof-42'});
    });
  });
}
