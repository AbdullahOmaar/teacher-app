import 'package:flutter/foundation.dart';

import 'package:mister/core/data/app_database.dart';
import 'package:mister/core/data/database_executor.dart'
    if (dart.library.io) 'package:mister/core/data/database_executor_io.dart'
    if (dart.library.js_interop) 'package:mister/core/data/database_executor_web.dart';
import 'package:mister/core/error/error_sink.dart';

/// فشل فتح القاعدة المحلية حتى بعد محاولة الاسترداد الواحدة —
/// يلتقطه `bootstrap` ويعرض شاشة خطأ الإقلاع المصممة بدل موت
/// التطبيق صامتًا (OFF-01). [cause] هو خطأ المحاولة الثانية.
class BootstrapDatabaseException implements Exception {
  BootstrapDatabaseException(this.cause);

  final Object cause;

  @override
  String toString() => 'BootstrapDatabaseException: $cause';
}

/// المسبار: أول استعلام فعلي — فتح Drift كسول، فالتلف وفشل
/// الهجرة لا يظهران عند إنشاء المنفّذ بل عند أول استخدام.
Future<void> _probe(AppDatabase db) => db.customSelect('SELECT 1').get();

/// فتح قاعدة الكاش المحلية بشبكة أمان (OFF-01):
///
/// 1. فتح + مسبار — نجاح = رجوع فوري (مسار النجاح العادي كما هو).
/// 2. أي فشل (تلف ملف/فشل هجرة) → إبلاغ المنفذ، إغلاق القاعدة
///    الفاشلة، حذف التخزين التالف، وفتح نظيف واحد أخير.
/// 3. فشل المحاولة الثانية → [BootstrapDatabaseException].
///
/// القاعدة كاش قراءة + طابور حضور يُعاد بناؤه من الخادم، فحذفها
/// عند التلف آمن — والبديل السابق كان تطبيقًا لا يقلع أبدًا.
/// المعاملات قابلة للحقن للاختبارات (fakes)؛ الافتراضي هو
/// التنفيذ الحقيقي على الجهاز.
Future<AppDatabase> openAppDatabaseWithRecovery({
  ErrorSink? sink,
  Future<AppDatabase> Function()? openDatabase,
  Future<void> Function()? resetStorage,
  @visibleForTesting Future<void> Function(AppDatabase db)? probeDatabase,
}) async {
  final report = sink ?? appErrorSink;
  final open = openDatabase ?? AppDatabase.openOnDevice;
  final reset = resetStorage ?? deleteDatabaseStorage;
  final probe = probeDatabase ?? _probe;

  AppDatabase? db;
  try {
    db = await open();
    await probe(db);
    return db;
  } catch (error, stack) {
    report.report(error, stack);
    if (db != null) {
      try {
        await db.close();
      } catch (_) {
        // إغلاق قاعدة مكسورة أصلًا: فشله لا يغيّر شيئًا —
        // الاسترداد يكمل لحذف التخزين وإعادة الفتح.
      }
      db = null;
    }
  }

  try {
    await reset();
  } catch (error, stack) {
    // حذف التالف بأفضل جهد: فشله مُبلَّغ، والمحاولة الأخيرة
    // للفتح هي الحسم — قد تنجح رغم فشل الحذف (تلف عابر).
    report.report(error, stack);
  }

  try {
    final recovered = await open();
    await probe(recovered);
    return recovered;
  } catch (error, stack) {
    report.report(error, stack);
    throw BootstrapDatabaseException(error);
  }
}
