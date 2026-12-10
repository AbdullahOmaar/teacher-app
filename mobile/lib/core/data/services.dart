import 'package:mister/features/attendance/domain/models/attendance.dart';
import 'package:mister/features/schedule/domain/models/session.dart';

/// عقود F1-T1 v1.1 (§4) — واجهات Services (عديمة الحالة).
/// الخدمة لا تعرف موديل Domain — تُرجع صفوفًا خامًا؛ الريبو وحده يحوّلها.

/// نتيجة استدعاء Edge Function — البيانات + رمز HTTP + كود الخطأ
/// (من جسم JSON `error.code` عند الفشل)؛ النجاح (2xx) بلا كود خطأ.
/// أخطاء النقل (بلا رد أصلًا) لا تعيد نتيجة — تُرمى AppError شبكة
/// (مرآة `invokeAssistant` في الويب: رمز + كود، لا نص خام).
class FunctionInvokeResult {
  const FunctionInvokeResult({
    required this.data,
    required this.status,
    this.errorCode,
  });

  /// بيانات الرد (JSON مفكوكًا) — null عند جسم فارغ.
  final Object? data;

  /// رمز HTTP كما رجع من الدالة.
  final int status;

  /// كود الخطأ من جسم الرد (`error.code`) — null عند النجاح.
  final String? errorCode;

  /// نجاح HTTP (2xx).
  bool get isSuccess => status >= 200 && status < 300;
}

/// العميل الوحيد — نظير lib/supabase.ts. يُبنى من إعدادات البيئة (dart-define).
/// كل أخطائه تخرج AppError بمفتاح ARB (عقود §5) — لا استثناء خام يعبر للريبو.
abstract class SupabaseService {
  /// معرّف المستخدم الحالي من جلسة Auth (null = لا جلسة).
  String? get currentUserId;

  /// قراءة مرتبة بـ created_at تصاعديًا (افتراضي الويب للقوائم).
  Future<List<Map<String, dynamic>>> select(String table,
      {required String columns, required Map<String, Object> filters,});

  /// قراءة بلا ترتيب افتراضي (views وقوائم خاصة).
  Future<List<Map<String, dynamic>>> selectUnordered(String table,
      {required String columns, required Map<String, Object> filters,});

  /// قراءة بنطاق على عمود (gte/lte) + فلاتر مساواة — لاستعلامات الحصص بالتاريخ.
  Future<List<Map<String, dynamic>>> selectRange(
    String table, {
    required String columns,
    required Map<String, Object> filters,
    required String rangeColumn,
    required Object from,
    required Object to,
  });

  /// قراءة بفلتر «ضمن قائمة» على عمود (in) + فلاتر مساواة.
  Future<List<Map<String, dynamic>>> selectIn(
    String table, {
    required String columns,
    required Map<String, Object> filters,
    required String inColumn,
    required List<Object> inValues,
  });

  /// قراءة صفحة واحدة مرتبة بعمود يختاره المتصل — لبنة التصفح
  /// (`fetchPaged` في الويب: 1000 صف/صفحة بلا حد PostgREST
  /// الافتراضي). `from`/`to` فهرسا الصفوف (شاملان) بعد الترتيب.
  Future<List<Map<String, dynamic>>> selectPaged(
    String table, {
    required String columns,
    required Map<String, Object> filters,
    required String orderColumn,
    required int from,
    required int to,
  });

  /// عدّ دقيق بلا صفوف (HEAD + count=exact — مرآة `count: 'exact',
  /// head: true` في الويب) — لعدّاد غير المقروء بلا جلب الصفوف.
  Future<int> countExact(
    String table, {
    required Map<String, Object> filters,
  });

  /// قراءة مرتبة تنازليًا بعمود يختاره المتصل + حد أقصى — لقوائم
  /// «الأحدث أولًا» (الملاحظات: 100 صف كما في الويب).
  Future<List<Map<String, dynamic>>> selectDesc(
    String table, {
    required String columns,
    required Map<String, Object> filters,
    required String orderColumn,
    required int limit,
  });

  /// حذف بفلاتر مساواة + «ضمن قائمة» على عمود + حد أدنى (gte) على
  /// عمود — لتنظيف التنبيهات المولَّدة أثناء الاستيراد نفسه
  /// (`guardian_notifications`: `in(session_id)` + `gte(created_at)`).
  Future<void> deleteRange(
    String table, {
    required Map<String, Object> filters,
    required String inColumn,
    required List<Object> inValues,
    required String rangeColumn,
    required Object rangeFrom,
  });

  /// قراءة بترتيب متعدد الأعمدة + حد اختياري — لقوائم الويب ذات
  /// الترتيب المركّب (حصص مجموعة: session_date ثم start_time تنازليًا
  /// بحد 24؛ تقييمات: assess_date ثم created_at تنازليًا بلا حد).
  Future<List<Map<String, dynamic>>> selectOrdered(
    String table, {
    required String columns,
    required Map<String, Object> filters,
    required List<({String column, bool ascending})> order,
    int? limit,
  });

  /// إدخال أو تحديث عند التعارض (idempotent) — لمزامنة الحضور.
  Future<void> upsertRow(String table, Map<String, dynamic> values,
      {required String onConflict,});

  /// إدخال/تحديث جماعي بنداء واحد — لحفظ الدرجات الجماعي في الويب
  /// (`upsert(upserts, { onConflict })`): ذرّي كنداء واحد، لا حلقة
  /// صفوف قد تنجح جزئيًا بصمت.
  Future<void> upsertRows(
    String table,
    List<Map<String, dynamic>> rows, {
    required String onConflict,
  });

  /// حذف بفلاتر مساواة + «ضمن قائمة» على عمود — لمسح الدرجات
  /// الجماعي في الويب (`.in('student_id', deletions)`).
  Future<void> deleteIn(
    String table, {
    required Map<String, Object> filters,
    required String inColumn,
    required List<Object> inValues,
  });

  Future<Map<String, dynamic>> insertRow(
      String table, Map<String, dynamic> values,);
  Future<Map<String, dynamic>> updateRow(
      String table, Map<String, dynamic> values,
      {required Map<String, Object> filters,});
  Future<void> deleteRow(String table, {required Map<String, Object> filters});

  /// حذف بفلاتر مساواة + شرط «العمود خالٍ» (IS NULL) — لإلغاء
  /// الدعوة المعلّقة فقط (`cancelTeamInvite` في الويب:
  /// `.is('user_id', null)`) — بلا قراءة مسبقة تتسابق مع الادعاء.
  Future<void> deleteRowIsNull(
    String table, {
    required Map<String, Object> filters,
    required String nullColumn,
  });
  Future<Map<String, dynamic>?> rpc(String name, Map<String, dynamic> params);
  Future<List<Map<String, dynamic>>> rpcList(
      String name, Map<String, dynamic> params,);

  /// RPC يعيد قيمة قياسية واحدة (مثل next_receipt_no — نص الإيصال) —
  /// rpc العادي يعيد صفًا فقط فيعيد null للقيم القياسية.
  Future<T?> rpcScalar<T>(String name, Map<String, dynamic> params);

  /// رابط موقّع قصير لملف في bucket خاص (مثل صور إثباتات الدفع).
  Future<String> createSignedUrl(
      String bucket, String path, int expiresInSeconds,);

  /// رفع بايتات ملف إلى bucket — بلا upsert افتراضيًا (مسار موجود =
  /// خطأ يُحتمل أن يُتسامح معه المتصل)؛ للإثباتات يولّد الخادم المسار
  /// عبر RPC. `upsert: true` لمسار الشعار فقط (عقود v3.10 §9-12:
  /// استبدال الشعار يكتب فوق نفس المسار `{teacherId}/logo.<ext>`).
  Future<void> uploadBytes(
    String bucket,
    String path,
    List<int> bytes,
    String contentType, {
    bool upsert = false,
  });

  /// حذف ملفات من bucket (تنظيف الشعار القديم/المحذوف — best-effort
  /// عند المتصل كما في `apiBrandLogo.ts`).
  Future<void> removeStorageFiles(String bucket, List<String> paths);

  /// استدعاء Edge Function بهوية المستدعي (JWT) — مثل
  /// `assistant-chat`. يعيد البيانات + الرمز + كود الخطأ (عند الفشل)؛
  /// ولا يرمي على رمز غير 2xx — المتصل يترجم (الرمز + الكود) لمفتاح
  /// ARB. فشل النقل وحده يرمي AppError شبكة.
  Future<FunctionInvokeResult> invokeFunction(
    String name,
    Map<String, dynamic> body,
  );
}

/// Drift — الكاش + الطابور (§2-7).
abstract class LocalStorageService {
  Future<void> putCachedSessions(List<Session> sessions);
  Future<List<Session>> cachedSessions(DateTime day);
  Future<void> enqueueAttendance(QueuedAttendanceItem item);
  Future<List<QueuedAttendanceItem>> readQueue();
  Future<void> removeFromQueue(String key);
}

/// flutter_secure_storage — الجلسة فقط (MASVS STORAGE).
abstract class SecureStorageService {
  Future<void> saveSession(String json);
  Future<String?> readSession();

  /// عند تسجيل الخروج / حذف الحساب.
  Future<void> clearAll();
}

/// connectivity_plus.
abstract class ConnectivityService {
  Stream<bool> get online;
}
