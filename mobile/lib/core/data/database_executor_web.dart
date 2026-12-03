import 'dart:async';
import 'dart:js_interop';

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
  final sqlite3 = await WasmSqlite3.loadFromUrl(Uri.parse('sqlite3.wasm'));
  return WasmDatabase(
    sqlite3: sqlite3,
    path: 'mister_cache',
    fileSystem: await IndexedDbFileSystem.open(dbName: 'mister_cache'),
  );
}

/// حذف قاعدة IndexedDB نفسها (`mister_cache`) — استرداد التلف
/// في `database_recovery.dart` (OFF-01). الحذف بأفضل جهد: أي
/// نتيجة (نجاح/خطأ/حظر من اتصال مفتوح) تُكمل — الحسم الحقيقي
/// هو نجاح إعادة الفتح والمسبار بعدها، لا نتيجة الحذف.
Future<void> deleteDatabaseStorage() async {
  final factory = _indexedDB;
  if (factory == null) return;
  final done = Completer<void>();
  void finish() {
    if (!done.isCompleted) done.complete();
  }

  final request = factory.deleteDatabase('mister_cache');
  request.onsuccess = finish.toJS;
  request.onerror = finish.toJS;
  request.onblocked = finish.toJS;
  await done.future;
}

@JS('indexedDB')
external _IDBFactory? get _indexedDB;

extension type _IDBFactory(JSObject _) implements JSObject {
  external _IDBRequest deleteDatabase(String name);
}

extension type _IDBRequest(JSObject _) implements JSObject {
  external set onsuccess(JSFunction? callback);
  external set onerror(JSFunction? callback);
  external set onblocked(JSFunction? callback);
}
