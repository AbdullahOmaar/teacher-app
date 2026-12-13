// واجهة فواتير المدرس — عقود F2-T1 v2.0 (§8-1) موسّعة بمزامنة
// الويب 2026-12-10 (خصم يدوي/إلغاء فاتورة/حضور شهر/سياق إيصال).
// تنفذها InvoicesRepositoryImpl (Supabase) وFakeInvoicesRepository.
// الكتابة المالية أونلاين فقط — لا طابور أوفلاين للمال أبدًا.
import 'package:mister/features/finance/domain/models/invoice.dart';
import 'package:mister/features/finance/domain/models/payment.dart';

/// حصة من شهر الفاتورة بحالة حضور الطالب — InvoiceMonthSession في الويب.
class InvoiceMonthSession {
  const InvoiceMonthSession({
    required this.sessionId,
    required this.sessionDate,
    required this.startTime,
    required this.status,
    required this.homeworkDone,
    required this.starred,
  });

  final String sessionId;
  final String sessionDate;
  final String startTime;

  /// 'p'|'l'|'m'|'a' أو null بلا حالة مسجلة.
  final String? status;
  final bool homeworkDone;
  final bool starred;
}

/// سياق إرسال الإيصال واتساب: ولي الأمر وقالب الإعدادات.
class ReceiptContact {
  const ReceiptContact({
    this.guardianName,
    this.guardianPhone,
    this.phone,
    this.whatsappTemplate,
  });

  final String? guardianName;
  final String? guardianPhone;
  final String? phone;

  /// قالب الإعدادات المخصص — null = القالب الافتراضي.
  final String? whatsappTemplate;
}

abstract class InvoicesRepository {
  Future<List<InvoiceListItem>> list(String teacherId);
  Future<InvoiceBalance?> get(String teacherId, String invoiceId);
  Future<List<InvoiceListItem>> listForStudent(
      String teacherId, String studentId,);
  Future<List<InvoiceLine>> lines(String teacherId, String invoiceId);
  Future<List<Payment>> payments(String teacherId, String invoiceId);
  Future<List<Payment>> paymentsForStudent(
      String teacherId, String studentId,);

  /// توليد فواتير شهر (YYYY-MM-01) بخصم عام اختياري لكل فاتورة
  /// وسببه (MR-D43): الخصم لا يتجاوز البند الأساسي لأي فاتورة وإلا
  /// رُفض الإصدار كله قبل أي كتابة. الملغاة لا تحجب إعادة الإصدار.
  /// يعيد المنشأة والمتخطاة وإجمالي التسجيلات المرشحة.
  Future<({int created, int skipped, int total})> generateMonth(
      String teacherId, String periodMonth,
      {String? studentId, double discount = 0, String? discountNote,});

  /// دفعة جديدة: تحقق مدخلات + حارس دفع زائد قبل حجز الإيصال +
  /// مفتاح عدم تكرار (MR-D12). رقم الإيصال من RPC حصرًا.
  Future<Payment> createPayment(
      String teacherId, String invoiceId, PaymentInput input,);

  /// عكس دفعة: الأصلية تبقى وتُعلَّم voided، وتُنشأ دفعة سالبة بنفس
  /// المبلغ والطريقة وبتاريخ الأصلية نفسها (MR-D18).
  Future<Payment> voidPayment(String teacherId, Payment payment);

  /// خصم يدوي على فاتورة صادرة (MR-D128): بند سالب بسبب إلزامي،
  /// لا يتجاوز إجمالي الفاتورة الحالي.
  Future<void> addDiscount(
      String teacherId, String invoiceId,
      {required double amount, required String reason,});

  /// إلغاء فاتورة صادرة (MR-D29/0086) عبر RPC void_invoice بسبب
  /// إلزامي — الخادم يرفض فاتورة عليها دفعات.
  Future<void> voidInvoice(
      String teacherId, String invoiceId, String reason,);

  /// حصص شهر الفاتورة حتى اليوم بحالات حضور الطالب — لورقة التسوية.
  Future<List<InvoiceMonthSession>> monthAttendance(
      String teacherId, InvoiceListItem invoice,);

  /// تسوية حضور على فاتورة: تغيّر حالة حضور حصة وتضيف بند تسوية.
  /// سبب التسوية إلزامي.
  Future<double> applyAttendanceAdjustment(
      String teacherId, InvoiceListItem invoice,
      {required String sessionId,
      required String sessionDate,
      required String newStatus,
      required String reason,});

  /// بيانات ولي الأمر وقالب واتساب لإرسال الإيصال.
  Future<ReceiptContact> receiptContact(
      String teacherId, String studentId,);
}
