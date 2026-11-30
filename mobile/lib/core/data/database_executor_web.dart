import 'package:drift/drift.dart';
import 'package:drift/wasm.dart';
import 'package:sqlite3/wasm.dart';

/// تنفيذ الويب — `drift/wasm.dart` بدل `drift/native.dart`:
/// الوحدة `sqlite3.wasm` تُحمَّل من جذر التطبيق (`mobile/web/`
/// — منسوخة من حزمة drift ‏2.35.4: `extension/devtools/build/`
/// ‏`sqlite3.wasm` — حدّثها من إصدارات `simolus3/sqlite3.dart`
/// عند ترقية sqlite3) وتُحفَظ البيانات في IndexedDB (نفس اسم
/// القاعدة) فتبقى عبر إعادة التحميل.
/// بلا عامل ويب وبلا `SharedArrayBuffer` عمدًا: التشغيل في السياق
/// الرئيسي يشتغل بلا رؤوس COOP/COEP خاصة — والكاش/الطابور صغيران
/// أصلًا (كاش قراءة + طابور حضور) فلا حاجة لعامل منفصل.
Future<QueryExecutor> createDatabaseExecutor() async {
  final sqlite3 = await WasmSqlite3.loadFromUrl(
    Uri.parse('sqlite3.wasm'),
  );
  return WasmDatabase(
    sqlite3: sqlite3,
    path: 'mister_cache',
    fileSystem: await IndexedDbFileSystem.open(
      dbName: 'mister_cache',
    ),
  );
}
