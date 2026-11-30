import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// تنفيذ الموبايل/سطح المكتب — الكود الأصلي حرفيًا: ملف في مجلد
/// مستندات التطبيق + `NativeDatabase` في الخلفية. بلا أي تغيير سلوك.
Future<QueryExecutor> createDatabaseExecutor() async {
  final dir = await getApplicationDocumentsDirectory();
  final file = File(p.join(dir.path, 'mister_cache.sqlite'));
  return NativeDatabase.createInBackground(file);
}
