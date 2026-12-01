import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/error_log/domain/error_report.dart';

/// قارئ سجل الأخطاء — عقود v3.10 ‏§9-12 (و): قراءة مباشرة من
/// `error_reports` (RLS: المالك فقط على صفوف حسابه). فشل القراءة
/// (قبل تطبيق 0053) ⇒ لقطة «مش مفعّل» مصممة — لا استثناء يصعد.
abstract class ErrorLogRepository {
  Future<ErrorLogSnapshot> last7Days(String teacherId);
}

class ErrorLogRepositoryImpl implements ErrorLogRepository {
  ErrorLogRepositoryImpl(this._service, {DateTime Function()? now})
      : _now = now ?? DateTime.now;

  final SupabaseService _service;
  final DateTime Function() _now;

  @override
  Future<ErrorLogSnapshot> last7Days(String teacherId) async {
    final now = _now();
    final sinceDay = DateTime(now.year, now.month, now.day - 6);
    try {
      // مرآة استعلام الويب: أحدث 500 صف تنازليًا ثم تصفية النافذة
      // محليًا (نفس دلالة حد الويب: الأحدث أولًا بحد 500).
      final rows = await _service.selectDesc(
        'error_reports',
        columns: 'created_at, kind, message',
        filters: {'teacher_id': teacherId},
        orderColumn: 'created_at',
        limit: 500,
      );
      final entries = rows
          .map(ErrorLogEntry.fromJson)
          .where((e) => !e.createdAt.toLocal().isBefore(sinceDay))
          .toList();
      final buckets = bucketErrorDays(entries, now);
      return ErrorLogData(
        buckets: buckets,
        todayCount: buckets.isEmpty ? 0 : buckets.last.count,
        latestMessage: entries.isEmpty ? null : entries.first.message,
      );
    } on AppError {
      return const ErrorLogNotActive();
    } catch (_) {
      return const ErrorLogNotActive();
    }
  }
}

/// قارئ وهمي لوضع البيانات الوهمية واللقطات: لقطة ثابتة بلا خادم.
class FakeErrorLogRepository implements ErrorLogRepository {
  FakeErrorLogRepository({ErrorLogSnapshot? snapshot})
      : _snapshot = snapshot ??
            ErrorLogData(
              buckets: bucketErrorDays(
                [
                  ErrorLogEntry(
                    createdAt: DateTime.now(),
                    kind: ErrorReportKind.unhandled,
                    message: 'بلاغ تجريبي من بطاقة سجل الأخطاء',
                  ),
                ],
                DateTime.now(),
              ),
              todayCount: 1,
              latestMessage: 'بلاغ تجريبي من بطاقة سجل الأخطاء',
            );

  final ErrorLogSnapshot _snapshot;

  @override
  Future<ErrorLogSnapshot> last7Days(String teacherId) async => _snapshot;
}
