import 'package:drift/drift.dart';

import 'package:mister/core/data/database_executor.dart'
    if (dart.library.io) 'package:mister/core/data/database_executor_io.dart'
    if (dart.library.js_interop)
      'package:mister/core/data/database_executor_web.dart';

part 'app_database.g.dart';

/// كاش قراءة محلي (Drift) — عقود §3: كاش حصص اليوم/الغد + القوائم.
/// تصميم عام بلا فقد: كل صف مخزّن = JSON الصف الخادمي كاملًا (payload)
/// فتُعاد بناء الموديلات من نفس fromJson — لا نسخة ثانية من الحقول.
class CachedEntities extends Table {
  /// 'session' | 'student' | 'group'
  TextColumn get entity => text()();
  TextColumn get id => text()();
  TextColumn get teacherId => text()();
  TextColumn get payload => text()();
  DateTimeColumn get cachedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {entity, id};
}

/// طابور حضور الأوفلاين — جدول محلي فقط (لا جدول خادم جديد).
/// payload = JSON قيمة الحضور (status/homework_done/starred).
class AttendanceQueueItems extends Table {
  TextColumn get key => text()();
  TextColumn get teacherId => text()();
  TextColumn get sessionId => text()();
  TextColumn get studentId => text()();
  TextColumn get payload => text()();
  DateTimeColumn get queuedAt => dateTime()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
  BoolColumn get failed => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DriftDatabase(tables: [CachedEntities, AttendanceQueueItems])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// قاعدة الجهاز الفعلية — المنفّذ حسب المنصة (ملف أصلي على
  /// الموبايل، ‏wasm + ‏IndexedDB على الويب — انظر
  /// `database_executor.dart`).
  static Future<AppDatabase> openOnDevice() async {
    return AppDatabase(await createDatabaseExecutor());
  }

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) async {
          if (from < 2) await m.createTable(attendanceQueueItems);
        },
      );
}
