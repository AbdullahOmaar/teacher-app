import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:mister/core/data/supabase_service.dart';

/// حالات بوابة الدخول بجوجل كما تراها الواجهة — مرآة
/// `GoogleGateState` في الويب.
enum GoogleGateState { checking, enabled, unavailable }

/// بوابة الدخول بجوجل (إصلاح العيب الحي 2026-11-28 — مرآة
/// `probeGoogleProviderEnabled` في الويب): بدء OAuth والمزود مطفأ
/// يرمي بالمستخدم إلى صفحة خطأ GoTrue الخام — خرق لقاعدة «لا خطأ
/// خام». البوابة تقرأ إعداد المشروع نفسه من `/auth/v1/settings`
/// قبل أي تحويل: جوجل مفعّل صراحةً (`external.google === true`) =
/// الباب مفتوح، وأي شيء آخر — مطفأ، رد غير سليم، فشل شبكة، مهلة —
/// = الباب مقفول (fail-closed) ويرى المستخدم الرسالة المصممة.
/// ولأن المصدر إعداد الخادم نفسه تشفى البوابة ذاتيًا لحظة تفعيل
/// المزود بلا إعادة نشر ولا قلب علم يدوي.
class GoogleProviderGate {
  GoogleProviderGate({
    http.Client? httpClient,
    String? supabaseUrl,
    String? anonKey,
  })  : _httpClient = httpClient ?? http.Client(),
        _supabaseUrl = supabaseUrl ?? AppConfig.supabaseUrl,
        _anonKey = anonKey ?? AppConfig.supabaseAnonKey;

  final http.Client _httpClient;
  final String _supabaseUrl;
  final String _anonKey;

  static const _timeout = Duration(milliseconds: 4000);

  Future<bool>? _cached;

  /// نتيجة البوابة مخزّنة لعمر الشاشة/الجلسة (فحص واحد عند أول
  /// حاجة): النتيجة نفسها تحكم زر الواجهة ومسار بدء التحويل معًا.
  Future<bool> enabled() => _cached ??= _probe();

  /// تفسير جسم إعدادات GoTrue: جوجل متاح فقط بقول صريح true.
  static bool enabledFromSettings(Object? body) {
    if (body is! Map) return false;
    final external = body['external'];
    if (external is! Map) return false;
    return external['google'] == true;
  }

  Future<bool> _probe() async {
    if (_supabaseUrl.isEmpty || _anonKey.isEmpty) return false;
    try {
      final base = _supabaseUrl.endsWith('/')
          ? _supabaseUrl.substring(0, _supabaseUrl.length - 1)
          : _supabaseUrl;
      final res = await _httpClient
          .get(
            Uri.parse('$base/auth/v1/settings'),
            headers: {'apikey': _anonKey},
          )
          .timeout(_timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) return false;
      return enabledFromSettings(jsonDecode(res.body));
    } catch (_) {
      // مصير واضح: فشل الفحص = «غير متاح» فيُعرض التصميم المهذب —
      // لا ابتلاع صامت، ولا زر يرمي بالمستخدم إلى صفحة خام.
      return false;
    }
  }
}
