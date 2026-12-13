// اختبارات ودجت F3-T15 — شاشات المالية (قائمة + مراجعة إثباتات +
// تفاصيل + طباعة) وبطاقة الإثباتات في الرئيسية، على الوهميات.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/finance/data/fake_invoices_repository.dart';
import 'package:mister/features/finance/data/fake_payment_proofs_repository.dart';
import 'package:mister/features/finance/data/fake_proof_extract_service.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/finance/domain/models/receipt_extraction.dart';
import 'package:mister/features/finance/printing/document_print_service.dart';
import 'package:mister/features/finance/ui/invoice_detail_view.dart';
import 'package:mister/features/finance/ui/invoices_view.dart';
import 'package:mister/features/home/ui/pending_proofs_card.dart';
import 'package:mister/features/settings/data/fake_settings_repository.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

Widget _app(
  Widget child, {
  ExtractRequestResult extractResult = const ExtractUnavailable(),
  FakeDocumentPrintService? printService,
}) {
  return ProviderScope(
    overrides: [
      currentTeacherIdProvider.overrideWith((ref) async => 'fake-teacher'),
      teacherRepositoryProvider.overrideWithValue(FakeTeacherRepository()),
      authGatewayProvider.overrideWithValue(FakeAuthGateway()),
      invoicesRepositoryProvider.overrideWithValue(FakeInvoicesRepository()),
      paymentProofsRepositoryProvider
          .overrideWithValue(FakePaymentProofsRepository()),
      proofExtractServiceProvider
          .overrideWithValue(FakeProofExtractService(extractResult)),
      documentPrintServiceProvider.overrideWithValue(
        printService ?? FakeDocumentPrintService(),
      ),
      settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('ar'), Locale('en')],
      home: child,
    ),
  );
}

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(375, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> _settle(WidgetTester tester) async {
  // الوهميات تتأخر 250ms — تقدّم زمني كافٍ بدل pumpAndSettle
  // (مؤشرات التحميل الدوّارة تمنع الاستقرار الكامل).
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('قائمة الفواتير: قسم مراجعة الإثباتات فوق القائمة',
      (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app(const InvoicesView()));
    await _settle(tester);
    expect(find.text('إثباتات دفع قيد المراجعة'), findsOneWidget);
    expect(find.text('طالب تجريبي'), findsWidgets);
    expect(find.text('طالبة تجريبية'), findsOneWidget);
  });

  testWidgets('شيت المراجعة: الاستخراج غير المتاح حالة مصممة لا خطأ',
      (tester) async {
    await tester.pumpWidget(_app(const InvoicesView()));
    await _settle(tester);
    await tester.tap(find.text('طالب تجريبي').first);
    await _settle(tester);
    expect(find.text('مراجعة إثبات دفع — طالب تجريبي'), findsOneWidget);
    await tester.tap(find.text('قراءة تلقائية من اللقطة'));
    await _settle(tester);
    expect(
      find.text('القراءة التلقائية لسه مش مفعّلة على المنصة — كمّل المراجعة يدوياً زي العادة.'),
      findsOneWidget,
    );
    // الاعتماد ما زال ممكنًا يدويًا (الاستخراج مساعدة لا بوابة).
    expect(find.text('اعتماد وتسجيل دفعة'), findsOneWidget);
  });

  testWidgets('شيت المراجعة: استخراج ناجح يعبّئ الحقول ويعرض المطابقة',
      (tester) async {
    const ok = ExtractOk(
      extraction: ReceiptExtraction(
        amount: 450,
        paidOn: '2026-11-06',
        method: PaymentMethod.instapay,
        confidence: ExtractionConfidence.high,
      ),
      comparison: ExtractComparison(amountMatch: false, methodMatch: null),
    );
    await tester.pumpWidget(_app(const InvoicesView(), extractResult: ok));
    await _settle(tester);
    await tester.tap(find.text('طالب تجريبي').first);
    await _settle(tester);
    await tester.tap(find.text('قراءة تلقائية من اللقطة'));
    await _settle(tester);
    expect(find.text('اللي اتقرأ من اللقطة'), findsOneWidget);
    expect(find.text('مختلف عن المدّعى — راجع اللقطة'), findsOneWidget);
    // الحقل اتعبّى بالمستخرَج (450) بدل المدّعى (300) — حقل البحث
    // في القائمة خلف الشيت، فنفحص كل الحقول.
    final fields = tester.widgetList<TextField>(find.byType(TextField));
    expect(fields.any((f) => f.controller?.text == '450'), isTrue);
  });

  testWidgets('شيت المراجعة: الاعتماد يسجّل ويغلق بتوست الإيصال',
      (tester) async {
    await tester.pumpWidget(_app(const InvoicesView()));
    await _settle(tester);
    await tester.tap(find.text('طالب تجريبي').first);
    await _settle(tester);
    await tester.ensureVisible(find.text('اعتماد وتسجيل دفعة'));
    await _settle(tester);
    await tester.tap(find.text('اعتماد وتسجيل دفعة'));
    await _settle(tester);
    expect(find.text('مراجعة إثبات دفع — طالب تجريبي'), findsNothing);
    expect(
      find.text('تم اعتماد الإثبات وتسجيل دفعة — إيصال رقم 2026-0004'),
      findsOneWidget,
    );
  });

  testWidgets('تفاصيل الفاتورة: البنود والدفعات وفتح شيت الإيصال للطباعة',
      (tester) async {
    _tall(tester);
    final printService = FakeDocumentPrintService();
    await tester.pumpWidget(
      _app(
        const InvoiceDetailView(invoiceId: 'inv-fake-1'),
        printService: printService,
      ),
    );
    await _settle(tester);
    expect(find.text('سجل الدفعات'), findsOneWidget);
    expect(find.text('طباعة الفاتورة'), findsOneWidget);
    await tester.tap(find.text('إيصال').first);
    await _settle(tester);
    expect(find.text('طباعة الإيصال'), findsWidgets);
    // شيت الإيصال/واتساب أولاً، ثم معاينة الطباعة بزرها.
    await tester.tap(find.text('طباعة الإيصال').last);
    await _settle(tester);
    await tester.tap(find.text('طباعة الإيصال').last);
    await _settle(tester);
    expect(printService.calls, hasLength(1));
    expect(printService.calls.single.documentName, 'receipt-2026-0001');
  });

  testWidgets('بطاقة الرئيسية: تظهر عند وجود معلّقات للمالك',
      (tester) async {
    await tester.pumpWidget(
      _app(const Scaffold(body: PendingProofsCard())),
    );
    await _settle(tester);
    expect(find.textContaining('إثباتات دفع معلّقة'), findsOneWidget);
  });
}
