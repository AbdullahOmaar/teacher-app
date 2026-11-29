/// نماذج التنبيهات — من `src/features/notifications/api.ts` حرفيًا
/// (عقود فيز 2 v2.0 §8-3؛ النوع في العقد `AlertItem`).
///
/// الأنواع والعتبات من ترويسة الويب: att (حصة اليوم بلا حضور مسجّل)،
/// ‏absence (غاب ≥ 3 مرات في آخر 30 يومًا)، prepaid (باقة نفدت أو
/// باقٍ ≤ 25%)، fin (رصيد طالب > 0 — مالك فقط)، grade (درجات < 50%)،
/// ‏proof (إثباتات معلّقة — مالك فقط)، backup (لا نسخة احتياطية
/// منذ ≥ 30 يومًا — مالك فقط، صامت لا يرفع شارة الجرس).
enum AlertKind { att, absence, prepaid, fin, proof, grade, backup }

/// فاتورة مستحقة مرفقة بتنبيه fin.
class AlertInvoiceRef {
  const AlertInvoiceRef({
    required this.invoiceId,
    required this.periodMonth,
    required this.groupName,
    required this.total,
    required this.paid,
    required this.balance,
  });

  final String invoiceId;
  final String periodMonth;
  final String groupName;
  final double total;
  final double paid;
  final double balance;
}

/// طالب منخفض في تنبيه grade.
class AlertLowStudent {
  const AlertLowStudent({
    required this.studentId,
    required this.studentName,
    required this.score,
    required this.maxScore,
    required this.pct,
    required this.waUrl,
  });

  final String studentId;
  final String studentName;
  final double score;
  final double maxScore;
  final int pct;

  /// رابط إرسال الدرجة لولي الأمر — null عند غياب أي رقم صالح.
  final String? waUrl;
}

/// عضو باقة في ملخّص prepaid المجمّع لمجموعة.
class AlertPrepaidMember {
  const AlertPrepaidMember({
    required this.studentId,
    required this.studentName,
    required this.left,
    required this.prepaid,
    required this.waUrl,
  });

  final String studentId;
  final String studentName;

  /// الحصص المتبقية في الباقة.
  final int left;

  /// حجم الباقة الكلي.
  final int prepaid;

  /// رابط تذكير واتساب لولي الأمر — null إن لا رقم.
  final String? waUrl;
}

class AlertItem {
  const AlertItem({
    required this.kind,
    required this.text,
    required this.to,
    this.detail,
    this.studentId,
    this.studentName,
    this.groupName,
    this.waUrl,
    this.invoices = const [],
    this.lowStudents = const [],
    this.prepaidMembers = const [],
    this.silent = false,
  });

  final AlertKind kind;

  /// نص التنبيه — مطابق لنص `fetchAlerts` في الويب.
  final String text;

  /// الوجهة عند الضغط — مسار ويب (`/students/:id`، `/attendance?session=`…
  /// ‏`/invoices`، `/backup`)؛ الواجهة تترجمه لمسار موبايل حيث يوجد،
  /// وإلا تعرض حالة «قريبًا» مهذبة — لا طريق مسدود ولا خطأ خام.
  final String to;

  /// سطر تفصيلي إضافي لشاشة الإشعارات فقط.
  final String? detail;
  final String? studentId;
  final String? studentName;
  final String? groupName;

  /// رابط واتساب خاص بالتنبيه نفسه — null إن لا رقم.
  /// (لا زر واتساب في هذه الدفعة: لا `url_launcher` في المشروع —
  /// فجوة مُبلَّغة باسمها؛ الرابط محفوظ في الموديل.)
  final String? waUrl;

  /// فواتير الطالب غير المسددة — لتنبيهات fin فقط.
  final List<AlertInvoiceRef> invoices;

  /// الطلاب تحت 50% بتفاصيلهم — لتنبيهات grade فقط.
  final List<AlertLowStudent> lowStudents;

  /// طلاب ملخّص باقات مجموعة واحدة — لتنبيهات prepaid المجمّعة فقط.
  final List<AlertPrepaidMember> prepaidMembers;

  /// صامت: يظهر في صفحة الإشعارات ولا يرفع شارة الجرس (backup).
  final bool silent;
}

/// قائمة المتأخرات كنص قابل للنسخ — نقل حرفي لـ `overdueListText`
/// في الويب: نصوص تنبيهات fin فقط، سطر لكل طالب.
String overdueListText(List<AlertItem> alerts) {
  return alerts
      .where((a) => a.kind == AlertKind.fin)
      .map((a) => a.text)
      .join('\n');
}
