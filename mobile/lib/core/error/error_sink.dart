import 'package:flutter/foundation.dart';

/// منفذ الإبلاغ عن الأخطاء غير المعالجة — شبكة أمان الإقلاع
/// (OFF-01/CON-02 من مراجعة فلاتر 2026-12-02).
///
/// كل الأخطاء التي لا تمسكها الشاشات (أخطاء إطار فلاتر، أخطاء
/// المنصة غير المتزامنة، أخطاء الإقلاع نفسها) تصبّ هنا بدل ما
/// تضيع صامتًا أو تقتل التطبيق بلا أثر. التنفيذ الافتراضي يطبع
/// في التصحيح فقط وصامت تمامًا في الإنتاج.
///
/// المنفذ (seam) مقصود: مراسل عقود §9-12 (`report_client_error`
/// — فيتشر سجل الأخطاء، PR #230) يركب هنا لاحقًا باستبدال
/// [appErrorSink] قبل الإقلاع، دون لمس أي موضع نداء. لا إرسال
/// شبكي في هذا المنفذ الافتراضي أبدًا.
abstract class ErrorSink {
  void report(Object error, StackTrace stackTrace);
}

/// التنفيذ الافتراضي: `debugPrint` في وضع التصحيح فقط —
/// في الإنتاج لا طباعة ولا إرسال (الفيتشر الكاملة عند #230).
class DebugErrorSink implements ErrorSink {
  const DebugErrorSink();

  @override
  void report(Object error, StackTrace stackTrace) {
    if (kDebugMode) {
      debugPrint('ErrorSink: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }
}

/// المنفذ النشط — قابل للاستبدال قبل `bootstrap` (اختبارات /
/// مراسل العقود لاحقًا). الافتراضي: [DebugErrorSink].
ErrorSink appErrorSink = const DebugErrorSink();

/// تركيب ملتقط الأخطاء العام: أخطاء إطار فلاتر المتزامنة +
/// أخطاء المنصة غير المتزامنة، وكلاهما يصبّ في [appErrorSink].
/// أخطاء الـzone يلتقطها `runZonedGuarded` في `bootstrap`
/// وتصبّ في نفس المنفذ.
void installGlobalErrorHandlers() {
  FlutterError.onError = (details) {
    appErrorSink.report(details.exception, details.stack ?? StackTrace.empty);
    // في التصحيح نحتفظ بعرض فلاتر المعتاد (الشاشة الحمراء/الطباعة)
    // فوق الإبلاغ؛ في الإنتاج الإبلاغ وحده هو المصير.
    if (kDebugMode) FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    appErrorSink.report(error, stack);
    // true = الخطأ اتعالج هنا — لا تصعيد لقتل العملية.
    return true;
  };
}
