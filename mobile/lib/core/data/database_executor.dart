import 'package:drift/drift.dart';

/// منشئ منفّذ قاعدة البيانات المحلية — خلف استيراد شرطي
/// (`database_executor_io.dart` على الموبايل/سطح المكتب،
/// `database_executor_web.dart` على الويب) لأن `dart:ffi`/`dart:io`
/// غير متاحين على الويب. الملف الافتراضي ده لا يُستخدم على أي منصة
/// مدعومة — يرمي فقط لو طُلب على منصة بلا تنفيذ.
Future<QueryExecutor> createDatabaseExecutor() =>
    throw UnsupportedError('لا منفّذ قاعدة بيانات لهذه المنصة');

/// حذف تخزين قاعدة البيانات المحلية بالكامل — خطوة الاسترداد في
/// `database_recovery.dart` عند تلف القاعدة (شبكة أمان الإقلاع
/// OFF-01): تُستدعى بعد إغلاق القاعدة الفاشلة وقبل إعادة الفتح.
Future<void> deleteDatabaseStorage() =>
    throw UnsupportedError('لا منفّذ قاعدة بيانات لهذه المنصة');
