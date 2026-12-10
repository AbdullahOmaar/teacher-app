// D145 — إيصال فاتورة ملغاة/دفعة معكوسة يبان «ملغاة» والمبلغ صفر
// (مرآة src/features/invoices/receiptStateD145.test.ts + بانر
// sheets.tsx في الويب). لقطة 375px للإيصال الملغى.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/finance/domain/models/invoice.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/finance/domain/receipt_state.dart';
import 'package:mister/features/finance/printing/receipt_document.dart';
import 'package:mister/l10n/app_localizations.dart';

InvoiceListItem _invoice({String status = 'issued', double? paid}) =>
    InvoiceListItem(
      invoiceId: 'inv-1',
      teacherId: 't-1',
      studentId: 'st-1',
      groupId: 'g-1',
      periodMonth: '2026-11-01',
      total: status == 'voided' ? 0 : 500,
      paid: paid ?? (status == 'voided' ? 0 : 50),
      balance: status == 'voided' ? 0 : 500 - (paid ?? 50),
      isPaid: status == 'voided',
      status: status,
      createdAt: DateTime.utc(2026, 11, 1),
      studentName: 'طالب تجريبي',
      studentCode: 'T-001',
      groupName: 'مجموعة تجريبية',
    );

Payment _payment({bool voided = false}) => Payment(
      id: 'pay-1',
      teacherId: 't-1',
      invoiceId: 'inv-1',
      amount: 50,
      method: PaymentMethod.cash,
      paidOn: '2026-11-05',
      receiptNo: '2026-0001',
      voided: voided,
      createdAt: DateTime.utc(2026, 11, 5),
    );

Widget _harness(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light(),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

ReceiptDocument _document(InvoiceListItem invoice, Payment payment) =>
    ReceiptDocument(
      brandTitle: 'سنتر النور التعليمي',
      logoUrl: null,
      accentHex: '#6c5ce7',
      printFontKey: null,
      invoice: invoice,
      lines: const [],
      payment: payment,
    );

const _banner = 'ملغاة — الفاتورة دي اتلغت والدفعة دي اتعكست، مش محصّلة';

void main() {
  setUpAll(() async {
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

  group('isReceiptVoided (D145)', () {
    test('فاتورة ملغاة = إيصال ملغى', () {
      expect(isReceiptVoided(_invoice(status: 'voided'), _payment()), isTrue);
    });

    test('دفعة معكوسة = إيصال ملغى', () {
      expect(isReceiptVoided(_invoice(), _payment(voided: true)), isTrue);
    });

    test('دفعة سليمة على فاتورة نشطة = إيصال عادي', () {
      expect(isReceiptVoided(_invoice(), _payment()), isFalse);
    });

    test('غياب status في صف الرصيد = صادرة (لا ملغاة صامتة)', () {
      final balance = InvoiceBalance.fromJson({
        'invoice_id': 'inv-1',
        'teacher_id': 't-1',
        'student_id': 'st-1',
        'group_id': 'g-1',
        'period_month': '2026-11-01',
        'total': 500,
        'paid': 50,
        'balance': 450,
        'is_paid': false,
      });
      expect(balance.status, 'issued');
    });
  });

  group('ReceiptDocument (D145)', () {
    testWidgets('فاتورة ملغاة: بانر «ملغاة» ومبلغ الدفعة صفر', (tester) async {
      await tester.pumpWidget(
        _harness(_document(_invoice(status: 'voided'), _payment())),
      );
      await tester.pump();
      expect(find.text(_banner), findsOneWidget);
      expect(find.text('50'), findsNothing);
    });

    testWidgets('دفعة معكوسة: بانر «ملغاة» ومبلغ الدفعة صفر', (tester) async {
      // إجمالي المدفوع من الـview يستثني المعكوسة أصلًا (paid=0).
      await tester.pumpWidget(
        _harness(_document(_invoice(paid: 0), _payment(voided: true))),
      );
      await tester.pump();
      expect(find.text(_banner), findsOneWidget);
      expect(find.text('50'), findsNothing);
    });

    testWidgets('دفعة سليمة: بلا بانر والمبلغ كما هو', (tester) async {
      await tester.pumpWidget(_harness(_document(_invoice(), _payment())));
      await tester.pump();
      expect(find.text(_banner), findsNothing);
      expect(find.text('50'), findsWidgets);
    });

    testWidgets('مستند إيصال ملغى — 375px فاتح', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final screen = _harness(
        _document(_invoice(status: 'voided'), _payment(voided: true)),
      );
      await tester.pumpWidget(screen);
      await tester.pump();
      await expectLater(
        find.byWidget(screen),
        matchesGoldenFile('goldens/d145_receipt_voided_light.png'),
      );
    });
  });
}
