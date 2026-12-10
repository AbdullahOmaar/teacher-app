// واجهة فواتير المدرس — عقود F2-T1 v2.0 (§8-1). تنفذها
// InvoicesRepositoryImpl (Supabase) و FakeInvoicesRepository (تطوير).
// الكتابة المالية أونلاين فقط — لا طابور أوفلاين للمال أبدًا.
import 'package:mister/features/finance/domain/models/invoice.dart';
import 'package:mister/features/finance/domain/models/payment.dart';

abstract class InvoicesRepository {
  Future<List<InvoiceListItem>> list(String teacherId);
  Future<InvoiceBalance?> get(String teacherId, String invoiceId);
  Future<List<InvoiceListItem>> listForStudent(
      String teacherId, String studentId,);
  Future<List<InvoiceLine>> lines(String teacherId, String invoiceId);
  Future<List<Payment>> payments(String teacherId, String invoiceId);
  Future<List<Payment>> paymentsForStudent(
      String teacherId, String studentId,);

  /// توليد فواتير شهر (YYYY-MM-01): يقرأ المجموعات والتسجيلات الفعّالة
  /// (طالب غير موقوف) وعدّادات الحضور/الحصص، ويحسب البند الأساسي بالمنطق
  /// النقي (billing.dart)، ويتخطى الفواتير القائمة لنفس الفترة.
  /// يعيد عدد المنشأة والمتخطاة.
  /// [discount] خصم عام لكل فاتورة (لا يتجاوز بندها الأساسي —
  /// MR-D43) و[discountNote] سببه الاختياري — مرآة IssueOptions.
  Future<({int created, int skipped})> generateMonth(
      String teacherId, String periodMonth,
      {String? studentId, double discount = 0, String? discountNote,});

  /// دفعة جديدة: حارس الدفع الزائد (3A-910) — المبلغ ≤ الرصيد الحي من
  /// invoice_balances قبل حجز رقم الإيصال؛ المقارنة بالقرش.
  /// رقم الإيصال من RPC ‏next_receipt_no حصرًا.
  Future<Payment> createPayment(
      String teacherId, String invoiceId, PaymentInput input,);

  /// عكس دفعة: الأصلية تبقى وتُعلَّم voided، وتُنشأ دفعة سالبة بنفس
  /// المبلغ والطريقة وبتاريخ اليوم، مرتبطة بـ reverses_payment_id.
  /// يعيد الدفعة العكسية.
  Future<Payment> voidPayment(String teacherId, Payment payment);

  /// تسوية حضور على فاتورة: تغيّر حالة حضور حصة وتضيف/تعدّل بند تسوية.
  /// سبب التسوية إلزامي (خطأ invoices_api_error_adjustment_reason).
  Future<double> applyAttendanceAdjustment(
      String teacherId, InvoiceListItem invoice,
      {required String sessionId,
      required String sessionDate,
      required String newStatus,
      required String reason,});
}
