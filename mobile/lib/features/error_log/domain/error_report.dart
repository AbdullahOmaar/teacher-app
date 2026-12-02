/// موديلات سجل أخطاء التطبيق — عقود v3.10 ‏§9-12 (و)، مرآة
/// `ErrorLogCard.tsx` + جدول `error_reports` (مهاجرة 0053).
library;

/// نوع بلاغ الخطأ — مقيد خادميًا بنفس القيم الثلاث.
enum ErrorReportKind {
  render('render'),
  unhandled('unhandled'),
  rejection('rejection');

  const ErrorReportKind(this.wireValue);

  final String wireValue;

  static ErrorReportKind fromWire(String? value) => switch (value) {
        'render' => ErrorReportKind.render,
        'rejection' => ErrorReportKind.rejection,
        _ => ErrorReportKind.unhandled,
      };
}

/// صف سجل واحد كما يُقرأ من `error_reports`.
class ErrorLogEntry {
  const ErrorLogEntry({
    required this.createdAt,
    required this.kind,
    required this.message,
  });

  factory ErrorLogEntry.fromJson(Map<String, dynamic> json) => ErrorLogEntry(
        createdAt: DateTime.parse(json['created_at'] as String),
        kind: ErrorReportKind.fromWire(json['kind'] as String?),
        message: json['message'] as String? ?? '',
      );

  final DateTime createdAt;
  final ErrorReportKind kind;
  final String message;
}

/// عدّاد يوم واحد في نافذة آخر 7 أيام.
class ErrorDayBucket {
  const ErrorDayBucket({required this.date, required this.count});

  /// تاريخ محلي `yyyy-mm-dd`.
  final String date;
  final int count;
}

/// عتبة تنبيه الأخطاء الموثقة: 10 أخطاء في اليوم للحساب
/// (`ERROR_ALERT_THRESHOLD` في الويب).
const errorAlertThreshold = 10;

String _dateStr(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// تجميع صفوف آخر 7 أيام في عدّادات يومية بالتاريخ المحلي —
/// دالة نقية (مرآة `bucketErrorDays` في الويب).
List<ErrorDayBucket> bucketErrorDays(
  List<ErrorLogEntry> rows,
  DateTime today,
) {
  final buckets = <ErrorDayBucket>[
    for (var i = 6; i >= 0; i--)
      ErrorDayBucket(
        date: _dateStr(DateTime(today.year, today.month, today.day - i)),
        count: 0,
      ),
  ];
  final byDate = {for (final b in buckets) b.date: buckets.indexOf(b)};
  final counts = List<int>.filled(buckets.length, 0);
  for (final row in rows) {
    final day = _dateStr(row.createdAt.toLocal());
    final idx = byDate[day];
    if (idx != null) counts[idx] += 1;
  }
  return [
    for (var i = 0; i < buckets.length; i++)
      ErrorDayBucket(date: buckets[i].date, count: counts[i]),
  ];
}

/// لقطة بطاقة سجل الأخطاء: بيانات حقيقية، أو «مش مفعّل» عندما
/// يفشل الاستعلام (قبل تطبيق 0053) — حالة مصممة بلا عدّادات وهمية
/// وبلا خطأ خام (مرآة مصير بطاقة الويب عند فشل الاستعلام).
sealed class ErrorLogSnapshot {
  const ErrorLogSnapshot();
}

class ErrorLogData extends ErrorLogSnapshot {
  const ErrorLogData({
    required this.buckets,
    required this.todayCount,
    required this.latestMessage,
  });

  final List<ErrorDayBucket> buckets;
  final int todayCount;
  final String? latestMessage;

  bool get alerting => todayCount >= errorAlertThreshold;
  bool get isEmpty => buckets.every((b) => b.count == 0);
}

class ErrorLogNotActive extends ErrorLogSnapshot {
  const ErrorLogNotActive();
}
