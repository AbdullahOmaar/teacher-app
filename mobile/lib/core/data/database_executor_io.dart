import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// تنفيذ الموبايل/سطح المكتب — الكود الأصلي حرفيًا: ملف في مجلد
/// مستندات التطبيق + `NativeDatabase` في الخلفية. بلا أي تغيير سلوك.
Future<QueryExecutor> createDatabaseExecutor() async {
  final dir = await getApplicationDocumentsDirectory();
  return NativeDatabase.createInBackground(_cacheFile(dir));
}

File _cacheFile(Directory dir) => File(p.join(dir.path, 'mister_cache.sqlite'));

/// حذف ملف الكاش وملفَّي SQLite الجانبيين (wal/shm) — استرداد
/// التلف في `database_recovery.dart` (OFF-01). غياب أي ملف =
/// لا شيء يُحذف (ليس خطأ).
Future<void> deleteDatabaseStorage() async {
  final dir = await getApplicationDocumentsDirectory();
  for (final suffix in ['', '-wal', '-shm']) {
    final file = File('${_cacheFile(dir).path}$suffix');
    if (await file.exists()) await file.delete();
  }
}
