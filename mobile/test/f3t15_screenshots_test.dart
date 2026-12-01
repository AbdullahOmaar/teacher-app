import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/finance/data/fake_invoices_repository.dart';
import 'package:mister/features/finance/data/fake_payment_proofs_repository.dart';
import 'package:mister/features/finance/data/fake_proof_extract_service.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/finance/domain/models/receipt_extraction.dart';
import 'package:mister/features/finance/printing/document_print_service.dart';
import 'package:mister/features/finance/printing/print_preview_sheet.dart';
import 'package:mister/features/finance/printing/receipt_document.dart';
import 'package:mister/features/finance/ui/invoice_detail_view.dart';
import 'package:mister/features/finance/ui/invoices_view.dart';
import 'package:mister/features/home/ui/pending_proofs_card.dart';
import 'package:mister/features/settings/data/fake_settings_repository.dart';
import 'package:mister/features/settings/ui/settings_sections.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

/// لقطات F3-T15: الفواتير (قسم الإثباتات + القائمة) + شيت المراجعة
/// بنتيجة استخراج + تفاصيل الفاتورة + مستند الإيصال للطباعة +
/// قسما خط الطباعة والماسكوت + بطاقة الرئيسية — 375px × فاتح/داكن،
/// عربي RTL، الساعة مثبّتة (سبت 2026-11-28 18:30).
/// التوليد: `flutter test --update-goldens test/f3t15_screenshots_test.dart`

List<Override> _overrides({ExtractRequestResult? extractResult}) => [
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
      teacherRepositoryProvider.overrideWithValue(FakeTeacherRepository()),
      authGatewayProvider.overrideWithValue(FakeAuthGateway()),
      invoicesRepositoryProvider.overrideWithValue(FakeInvoicesRepository()),
      paymentProofsRepositoryProvider
          .overrideWithValue(FakePaymentProofsRepository()),
      proofExtractServiceProvider.overrideWithValue(
        FakeProofExtractService(extractResult ?? const ExtractUnavailable()),
      ),
      documentPrintServiceProvider
          .overrideWithValue(FakeDocumentPrintService()),
      settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
      nowProvider.overrideWithValue(() => DateTime(2026, 11, 28, 18, 30)),
    ];

Widget _harness(
  Widget child, {
  required bool dark,
  ExtractRequestResult? extractResult,
}) {
  return ProviderScope(
    overrides: _overrides(extractResult: extractResult),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      home: child,
    ),
  );
}

void _phoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(375, 812);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> _pumpSettled(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 2000));
  await tester.pump();
}

void main() {
  final pinnedNow = DateTime(2026, 11, 28, 18, 30);

  setUpAll(() async {
    FakeDatabase.nowFn = () => pinnedNow;
    TestWidgetsFlutterBinding.ensureInitialized();
    final loader = FontLoader('IBM Plex Sans Arabic');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(
        rootBundle.load('assets/fonts/IBMPlexSansArabic-$weight.ttf'),
      );
    }
    await loader.load();
    final iconsLoader = FontLoader('MaterialIcons');
    iconsLoader.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await iconsLoader.load();
  });

  group('F3-T15 — المالية', () {
    testWidgets('شاشة الفواتير — فاتح', (tester) async {
      _phoneSize(tester);
      const screen = InvoicesView();
      await tester.pumpWidget(_harness(screen, dark: false));
      await _pumpSettled(tester);
      await expectLater(
        find.byWidget(screen),
        matchesGoldenFile('goldens/f3t15_invoices_light.png'),
      );
    });

    testWidgets('شاشة الفواتير — داكن', (tester) async {
      _phoneSize(tester);
      const screen = InvoicesView();
      await tester.pumpWidget(_harness(screen, dark: true));
      await _pumpSettled(tester);
      await expectLater(
        find.byWidget(screen),
        matchesGoldenFile('goldens/f3t15_invoices_dark.png'),
      );
    });

    testWidgets('تفاصيل الفاتورة — فاتح', (tester) async {
      _phoneSize(tester);
      const screen = InvoiceDetailView(invoiceId: 'inv-fake-1');
      await tester.pumpWidget(_harness(screen, dark: false));
      await _pumpSettled(tester);
      await expectLater(
        find.byWidget(screen),
        matchesGoldenFile('goldens/f3t15_invoice_detail_light.png'),
      );
    });

    testWidgets('شيت المراجعة — استخراج ناجح — فاتح', (tester) async {
      _phoneSize(tester);
      const screen = InvoicesView();
      await tester.pumpWidget(
        _harness(
          screen,
          dark: false,
          extractResult: const ExtractOk(
            extraction: ReceiptExtraction(
              amount: 450,
              paidOn: '2026-11-06',
              method: PaymentMethod.instapay,
              confidence: ExtractionConfidence.high,
            ),
            comparison: ExtractComparison(
              amountMatch: false,
              methodMatch: null,
            ),
          ),
        ),
      );
      await _pumpSettled(tester);
      await tester.tap(find.text('طالب تجريبي').first);
      await _pumpSettled(tester);
      await tester.tap(find.text('قراءة تلقائية من اللقطة'));
      await _pumpSettled(tester);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/f3t15_review_extract_light.png'),
      );
    });

    testWidgets('مستند الإيصال للطباعة — فاتح', (tester) async {
      _phoneSize(tester);
      // جلب بيانات الوهمي بـ runAsync: تأخيره الزمني الحقيقي لا
      // يكتمل على ساعة الاختبار الوهمية بلا ضخّ.
      final data = await tester.runAsync(() async {
        final invoices = FakeInvoicesRepository();
        final invoice = (await invoices.list('t-1')).first;
        final payment =
            (await invoices.payments('t-1', invoice.invoiceId)).first;
        final lines = await invoices.lines('t-1', invoice.invoiceId);
        return (invoice: invoice, payment: payment, lines: lines);
      });
      final invoice = data!.invoice;
      final payment = data.payment;
      final lines = data.lines;
      final screen = Scaffold(
        body: PrintPreviewSheet(
          title: 'إيصال 2026-0001',
          printLabel: 'طباعة الإيصال',
          documentName: 'receipt-2026-0001',
          document: ReceiptDocument(
            brandTitle: 'سنتر النور التعليمي',
            logoUrl: null,
            accentHex: '#6c5ce7',
            printFontKey: null,
            invoice: invoice,
            lines: lines,
            payment: payment,
          ),
        ),
      );
      await tester.pumpWidget(_harness(screen, dark: false));
      await _pumpSettled(tester);
      await expectLater(
        find.byWidget(screen),
        matchesGoldenFile('goldens/f3t15_receipt_print_light.png'),
      );
    });

    testWidgets('قسما خط الطباعة والماسكوت — فاتح', (tester) async {
      _phoneSize(tester);
      final screen = Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SettingsPrintFontSection(value: null, onChanged: (_) {}),
            const SizedBox(height: 24),
            const Divider(),
            SettingsMascotSection(showMascot: true, onChanged: (_) {}),
          ],
        ),
      );
      await tester.pumpWidget(_harness(screen, dark: false));
      await _pumpSettled(tester);
      await expectLater(
        find.byWidget(screen),
        matchesGoldenFile('goldens/f3t15_settings_sections_light.png'),
      );
    });

    testWidgets('بطاقة إثباتات الرئيسية — فاتح', (tester) async {
      _phoneSize(tester);
      final screen = Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: const [PendingProofsCard()],
        ),
      );
      await tester.pumpWidget(_harness(screen, dark: false));
      await _pumpSettled(tester);
      await expectLater(
        find.byWidget(screen),
        matchesGoldenFile('goldens/f3t15_home_proofs_light.png'),
      );
    });
  });
}
