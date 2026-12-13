import 'package:flutter/foundation.dart';
import 'package:mister/core/config/app_flavor.dart';
import 'package:mister/core/data/network_policy.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/supabase_error_mapper.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// إعدادات البيئة — من --dart-define فقط (لا أسرار في الكود).
/// الفلافيور (dev/prod) يختار البيئة بالاسم من نقطة الدخول ويحرسها
/// عبر [AppConfig.configure]؛ القيم نفسها لا تتغير أبدًا.
class AppConfig {
  const AppConfig._();

  static AppFlavor _flavor = AppFlavor.prod;

  /// فلافيور البناء الحالي — يُضبط من نقطة الدخول قبل أي قراءة.
  static AppFlavor get flavor => _flavor;

  static String _supabaseUrl = const String.fromEnvironment('SUPABASE_URL');
  static String _supabaseAnonKey =
      const String.fromEnvironment('SUPABASE_ANON_KEY');

  static String get supabaseUrl => _supabaseUrl;
  static String get supabaseAnonKey => _supabaseAnonKey;

  static String _webOrigin = const String.fromEnvironment('WEB_ORIGIN');

  /// أصل موقع الويب العام (روابط الصفحة العامة) — من `--dart-define`
  /// فقط، بلا قيمة افتراضية في الكود. الفارغ = «بلا أصل مهيأ»:
  /// الروابط (مشاركة/فتح) غير متاحة بحالة مصممة — مش خطأ إقلاع.
  /// dev = أصل الديمو الموثّق حيًا (`teacher-app-prod.pages.dev`)؛
  /// prod = بلا قيمة حتى تأكيد المدير/المالك لأصل الإنتاج.
  static String get webOrigin => _webOrigin;

  /// اختبارات فقط: يثبّت أصل الويب (بلا dart-define في `flutter test`).
  @visibleForTesting
  static set webOriginForTest(String value) => _webOrigin = value;

  /// تُستدعى مرة واحدة من نقطة الدخول (main / main_dev / main_prod)
  /// قبل الإقلاع — تضبط الفلافيور وتفرض حرس البيئة.
  static void configure(AppFlavor flavor) {
    final resolved = resolveFlavorConfig(
      flavor,
      supabaseUrl: _supabaseUrl,
      supabaseAnonKey: _supabaseAnonKey,
      webOrigin: _webOrigin,
    );
    _flavor = flavor;
    _supabaseUrl = resolved.supabaseUrl;
    _supabaseAnonKey = resolved.supabaseAnonKey;
    _webOrigin = resolved.webOrigin;
  }
}

/// العميل الوحيد — نظير lib/supabase.ts في الويب.
/// أي نداء Supabase في التطبيق يمر من هنا حصرًا (بوابة خروج F1-T4).
/// كل نداء محكوم بمهلة [NetworkPolicy] (قراءة/كتابة/رفع/دوال) —
/// انقضاؤها يخرج `AppError.timeout()` عبر [mapSupabaseError]،
/// فلا نداء معلّق للأبد (إصلاح OFF-02).
class SupabaseServiceImpl implements SupabaseService {
  SupabaseServiceImpl(this.client);

  /// يُبنى مرة واحدة عند الإقلاع (F1-T5 يربطه بدورة الجلسة).
  final SupabaseClient client;

  @override
  String? get currentUserId => client.auth.currentUser?.id;

  @override
  Future<List<Map<String, dynamic>>> select(
    String table, {
    required String columns,
    required Map<String, Object> filters,
  }) async {
    try {
      var query = client.from(table).select(columns);
      for (final entry in filters.entries) {
        query = query.eq(entry.key, entry.value);
      }
      final result = await query.order('created_at').withReadTimeout();
      return (result as List).cast<Map<String, dynamic>>();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  /// استعلام بلا ترتيب افتراضي (للـviews والقوائم الخاصة).
  @override
  Future<List<Map<String, dynamic>>> selectUnordered(
    String table, {
    required String columns,
    required Map<String, Object> filters,
  }) async {
    try {
      var query = client.from(table).select(columns);
      for (final entry in filters.entries) {
        query = query.eq(entry.key, entry.value);
      }
      final result = await query.withReadTimeout();
      return (result as List).cast<Map<String, dynamic>>();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> selectRange(
    String table, {
    required String columns,
    required Map<String, Object> filters,
    required String rangeColumn,
    required Object from,
    required Object to,
  }) async {
    try {
      var query = client.from(table).select(columns);
      for (final entry in filters.entries) {
        query = query.eq(entry.key, entry.value);
      }
      final result = await query
          .gte(rangeColumn, from)
          .lte(rangeColumn, to)
          .order('session_date')
          .withReadTimeout();
      return (result as List).cast<Map<String, dynamic>>();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> selectIn(
    String table, {
    required String columns,
    required Map<String, Object> filters,
    required String inColumn,
    required List<Object> inValues,
  }) async {
    try {
      var query = client.from(table).select(columns);
      for (final entry in filters.entries) {
        query = query.eq(entry.key, entry.value);
      }
      final result = await query.inFilter(inColumn, inValues).withReadTimeout();
      return (result as List).cast<Map<String, dynamic>>();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> selectPaged(
    String table, {
    required String columns,
    required Map<String, Object> filters,
    required String orderColumn,
    required int from,
    required int to,
  }) async {
    try {
      var query = client.from(table).select(columns);
      for (final entry in filters.entries) {
        query = query.eq(entry.key, entry.value);
      }
      final result = await query
          .order(orderColumn, ascending: true)
          .range(from, to)
          .withReadTimeout();
      return (result as List).cast<Map<String, dynamic>>();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  /// عدّ دقيق بلا صفوف — `count()` طلب HEAD (مرآة `count: 'exact',
  /// head: true` في الويب)؛ RLS تطبَّق كما في القراءة.
  @override
  Future<int> countExact(
    String table, {
    required Map<String, Object> filters,
  }) async {
    try {
      var query = client.from(table).count();
      for (final entry in filters.entries) {
        query = query.eq(entry.key, entry.value);
      }
      return await query.withReadTimeout();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  /// قراءة «الأحدث أولًا» بحد أقصى — `order(desc).limit(n)` حرفيًا.
  @override
  Future<List<Map<String, dynamic>>> selectDesc(
    String table, {
    required String columns,
    required Map<String, Object> filters,
    required String orderColumn,
    required int limit,
  }) async {
    try {
      var query = client.from(table).select(columns);
      for (final entry in filters.entries) {
        query = query.eq(entry.key, entry.value);
      }
      final result = await query
          .order(orderColumn, ascending: false)
          .limit(limit)
          .withReadTimeout();
      return (result as List).cast<Map<String, dynamic>>();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<void> deleteRange(
    String table, {
    required Map<String, Object> filters,
    required String inColumn,
    required List<Object> inValues,
    required String rangeColumn,
    required Object rangeFrom,
  }) async {
    try {
      var query = client.from(table).delete();
      for (final entry in filters.entries) {
        query = query.eq(entry.key, entry.value);
      }
      await query
          .inFilter(inColumn, inValues)
          .gte(rangeColumn, rangeFrom)
          .withWriteTimeout();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> selectOrdered(
    String table, {
    required String columns,
    required Map<String, Object> filters,
    required List<({String column, bool ascending})> order,
    int? limit,
  }) async {
    try {
      var query = client.from(table).select(columns);
      for (final entry in filters.entries) {
        query = query.eq(entry.key, entry.value);
      }
      PostgrestTransformBuilder<PostgrestList> ordered = query;
      for (final o in order) {
        ordered = ordered.order(o.column, ascending: o.ascending);
      }
      final result = await (limit == null ? ordered : ordered.limit(limit))
          .withReadTimeout();
      return (result as List).cast<Map<String, dynamic>>();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<void> upsertRows(
    String table,
    List<Map<String, dynamic>> rows, {
    required String onConflict,
  }) async {
    try {
      await client
          .from(table)
          .upsert(rows, onConflict: onConflict)
          .withWriteTimeout();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<void> deleteIn(
    String table, {
    required Map<String, Object> filters,
    required String inColumn,
    required List<Object> inValues,
  }) async {
    try {
      var query = client.from(table).delete();
      for (final entry in filters.entries) {
        query = query.eq(entry.key, entry.value);
      }
      await query.inFilter(inColumn, inValues).withWriteTimeout();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<void> upsertRow(
    String table,
    Map<String, dynamic> values, {
    required String onConflict,
  }) async {
    try {
      await client
          .from(table)
          .upsert(values, onConflict: onConflict)
          .withWriteTimeout();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  /// إدخال/تحديث يعيد الصف — تُستخدم من الريبو فقط.
  @override
  Future<Map<String, dynamic>> insertRow(
    String table,
    Map<String, dynamic> values,
  ) async {
    try {
      final result = await client
          .from(table)
          .insert(values)
          .select()
          .single()
          .withWriteTimeout();
      return result;
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<Map<String, dynamic>> updateRow(
    String table,
    Map<String, dynamic> values, {
    required Map<String, Object> filters,
  }) async {
    try {
      var query = client.from(table).update(values);
      for (final entry in filters.entries) {
        query = query.eq(entry.key, entry.value);
      }
      final result = await query.select().single().withWriteTimeout();
      return result;
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<void> deleteRow(
    String table, {
    required Map<String, Object> filters,
  }) async {
    try {
      var query = client.from(table).delete();
      for (final entry in filters.entries) {
        query = query.eq(entry.key, entry.value);
      }
      await query.withWriteTimeout();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<void> deleteRowIsNull(
    String table, {
    required Map<String, Object> filters,
    required String nullColumn,
  }) async {
    try {
      var query = client.from(table).delete();
      for (final entry in filters.entries) {
        query = query.eq(entry.key, entry.value);
      }
      await query.isFilter(nullColumn, null).withWriteTimeout();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<Map<String, dynamic>?> rpc(
    String name,
    Map<String, dynamic> params,
  ) async {
    try {
      final result =
          await client.rpc<dynamic>(name, params: params).withReadTimeout();
      if (result is Map<String, dynamic>) return result;
      return null;
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  /// RPC يعيد قائمة صفوف (مثل claim_teacher_invites عند الحاجة).
  @override
  Future<List<Map<String, dynamic>>> rpcList(
    String name,
    Map<String, dynamic> params,
  ) async {
    try {
      final result =
          await client.rpc<dynamic>(name, params: params).withReadTimeout();
      if (result is List) return result.cast<Map<String, dynamic>>();
      return const [];
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<T?> rpcScalar<T>(String name, Map<String, dynamic> params) async {
    try {
      final result =
          await client.rpc<dynamic>(name, params: params).withReadTimeout();
      if (result is T) return result;
      return null;
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<String> createSignedUrl(
      String bucket, String path, int expiresInSeconds,) async {
    try {
      return await client.storage
          .from(bucket)
          .createSignedUrl(path, expiresInSeconds)
          .withReadTimeout();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<void> uploadBytes(
    String bucket,
    String path,
    List<int> bytes,
    String contentType, {
    bool upsert = false,
  }) async {
    try {
      await client.storage
          .from(bucket)
          .uploadBinary(
            path,
            Uint8List.fromList(bytes),
            fileOptions: FileOptions(contentType: contentType, upsert: upsert),
          )
          .withUploadTimeout();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<void> removeStorageFiles(String bucket, List<String> paths) async {
    try {
      await client.storage.from(bucket).remove(paths).withWriteTimeout();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  /// استدعاء Edge Function — `functions.invoke` يعيد `FunctionResponse`
  /// (بيانات + رمز) على النجاح، ويرمي `FunctionException` (رمز +
  /// تفاصيل) على أي رمز غير 2xx، و`FunctionsFetchException` (رمز 0)
  /// على فشل النقل. هنا تُترجم الاستثناءات لنتيجة (رمز + كود) بلا رمي
  /// على رمز HTTP — والمتصل يقرر الترجمة لمفتاح ARB.
  @override
  Future<FunctionInvokeResult> invokeFunction(
    String name,
    Map<String, dynamic> body,
  ) async {
    try {
      final response =
          await client.functions.invoke(name, body: body).withFunctionTimeout();
      return FunctionInvokeResult(
        data: response.data,
        status: response.status,
      );
    } on FunctionException catch (e) {
      return FunctionInvokeResult(
        data: e.details,
        status: e.status,
        errorCode: _functionErrorCode(e.details),
      );
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  /// كود الخطأ من تفاصيل الاستثناء (`{error: {code}}` — شكل الويب) —
  /// نص غير JSON أو شكل آخر ← null (يكفي الرمز للترجمة).
  static String? _functionErrorCode(Object? details) {
    if (details is Map<String, dynamic>) {
      final error = details['error'];
      if (error is Map<String, dynamic> && error['code'] is String) {
        return error['code'] as String;
      }
    }
    return null;
  }
}
