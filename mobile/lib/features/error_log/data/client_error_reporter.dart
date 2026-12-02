import 'package:flutter/foundation.dart';
import 'package:mister/app_build_info.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/features/error_log/domain/error_report.dart';

/// مُرسِل سجل أخطاء الإنتاج الداخلي — مرآة `lib/errorReporter.ts`
/// في الويب حرفيًا (مهاجرة 0053): الكتابة عبر RPC ‏
/// `report_client_error` وحده، بعد تجريد الحمولة (بريد/روابط/
/// توكنات) وقصّ الأطوال، وبوابة تكرار (نفس النوع+الرسالة مرة كل
/// 30 ثانية، وبحد 50 بلاغًا للجلسة). لا يرمي أبدًا — فشل الإبلاغ
/// مصيره الموثق: إسقاط صامت بأثر تحكّم فقط (لا حلقة بلاغات).
abstract class ClientErrorReporter {
  /// إرسال بلاغ واحد — لا يرمي أبدًا مهما حدث.
  void report(
    ErrorReportKind kind,
    Object error, {
    String? stackTrace,
    String? route,
  });

  /// سياق المدرّس الحالي للبلاغات (يضبطه جسر الهوية عند حلّها).
  void setTeacherContext(String? teacherId);
}

const _messageCap = 2000;
const _stackCap = 8000;
const _routeCap = 300;
const _dedupeWindowMs = 30000;
const _maxReportsPerSession = 50;

final _emailRe = RegExp(r'[\w.+-]+@[\w-]+(?:\.[\w-]+)+');
final _urlRe = RegExp(r'https?://\S+');
final _tokenRe = RegExp(r'[A-Za-z0-9+/=_-]{24,}');

/// تنظيف نص حر قبل الإرسال: حذف بريد/روابط/شبيهات توكن + قصّ الطول.
String sanitizeErrorText(String raw, int cap) {
  final cleaned = raw
      .replaceAll(_emailRe, '[email]')
      .replaceAll(_urlRe, '[url]')
      .replaceAll(_tokenRe, '[token]')
      .trim();
  return cleaned.length > cap ? cleaned.substring(0, cap) : cleaned;
}

/// رسالة خطأ مقروءة من أي قيمة مرمية — بلا أي بيانات إضافية.
/// (الويب يقرأ `Error.message`؛ في دارت `toString` هي المقابل —
/// و`AppError.toString` آمن بالتصميم: نوع + مفتاح فقط.)
String errorMessageOf(Object error) {
  if (error is Error || error is Exception) {
    final message = error.toString();
    return message.isNotEmpty ? message : 'Error';
  }
  if (error is String) return error;
  return 'unknown error';
}

/// بوابة منع التكرار/الإغراق: نفس المفتاح مرة واحدة كل نافذة،
/// وبحد أقصى لعدد بلاغات الجلسة — دالة نقية قابلة للاختبار
/// (مرآة `createDedupeGate`).
class DedupeGate {
  DedupeGate({
    this.windowMs = _dedupeWindowMs,
    this.maxPerSession = _maxReportsPerSession,
  });

  final int windowMs;
  final int maxPerSession;
  final _lastSentAt = <String, int>{};
  int _sent = 0;

  /// true = يُسمح بالإرسال (ويُحجز الموضع).
  bool allow(String key, int nowMs) {
    if (_sent >= maxPerSession) return false;
    final last = _lastSentAt[key];
    if (last != null && nowMs - last < windowMs) return false;
    _lastSentAt[key] = nowMs;
    _sent += 1;
    return true;
  }
}

/// تنفيذ المُرسِل على SupabaseService (RPC وحده).
class SupabaseClientErrorReporter implements ClientErrorReporter {
  SupabaseClientErrorReporter(
    SupabaseService service, {
    DedupeGate? gate,
    int Function()? nowMs,
    String? Function()? routeResolver,
  })  : _service = service,
        _serviceResolver = null,
        _gate = gate ?? DedupeGate(),
        _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch),
        _routeResolver = routeResolver;

  /// مُرسِل بحلٍّ كسول للخدمة: بناء المُرسِل نفسه لا يمسّ أي
  /// عميل (المزوّد الافتراضي يُقرأ من جسر الهوية في `MisterApp`
  /// حتى في أغلفة اختبار بلا Supabase مهيّأ) — الحلّ يحدث داخل
  /// `report` المحمي، وفشله يُسقط البلاغ بصمت كأي فشل إرسال.
  SupabaseClientErrorReporter.deferred(
    SupabaseService Function() resolver, {
    DedupeGate? gate,
    int Function()? nowMs,
    String? Function()? routeResolver,
  })  : _service = null,
        _serviceResolver = resolver,
        _gate = gate ?? DedupeGate(),
        _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch),
        _routeResolver = routeResolver;

  final SupabaseService? _service;
  final SupabaseService Function()? _serviceResolver;
  final DedupeGate _gate;
  final int Function() _nowMs;

  /// حلّال المسار الحالي (pathname فقط بلا معطيات بحث) — يضبطه
  /// الإقلاع من الراوتر؛ غيابه ⇒ بلاغ بلا مسار.
  final String? Function()? _routeResolver;

  String? _teacherId;

  @override
  void setTeacherContext(String? teacherId) => _teacherId = teacherId;

  @override
  void report(
    ErrorReportKind kind,
    Object error, {
    String? stackTrace,
    String? route,
  }) {
    try {
      final message = sanitizeErrorText(errorMessageOf(error), _messageCap);
      if (message.isEmpty) return;
      if (!_gate.allow('${kind.wireValue}:$message', _nowMs())) return;
      final rawStack = stackTrace ?? _stackOf(error);
      final stack =
          rawStack == null ? null : sanitizeErrorText(rawStack, _stackCap);
      final rawRoute = route ?? _routeResolver?.call();
      final cleanRoute = rawRoute == null
          ? null
          : (rawRoute.length > _routeCap
              ? rawRoute.substring(0, _routeCap)
              : rawRoute);
      // إرسال نارٌ ونسيان: أي فشل يسقط البلاغ بصمت (أثر تحكم في
      // التصحيح فقط) — ولا يتحول فشل المُرسِل لبلاغ جديد (لا حلقة).
      final service = _service ?? _serviceResolver!();
      service.rpc('report_client_error', {
        'p_teacher_id': _teacherId,
        'p_kind': kind.wireValue,
        'p_message': message,
        'p_stack': stack,
        'p_route': cleanRoute,
        'p_app_version': AppBuildInfo.version,
      }).then((_) {}, onError: (Object e) {
        if (kDebugMode) debugPrint('[error-reporter] report dropped: $e');
      },);
    } catch (e) {
      if (kDebugMode) debugPrint('[error-reporter] report dropped: $e');
    }
  }

  String? _stackOf(Object error) {
    if (error is Error && error.stackTrace != null) {
      return error.stackTrace.toString();
    }
    return null;
  }
}

/// مُرسِل وهمي لوضع البيانات الوهمية والاختبارات: يجمع البلاغات
/// في الذاكرة ولا يتصل بأي خادم.
class FakeClientErrorReporter implements ClientErrorReporter {
  final reports = <({ErrorReportKind kind, Object error, String? route})>[];
  String? teacherId;

  @override
  void setTeacherContext(String? teacherId) => this.teacherId = teacherId;

  @override
  void report(
    ErrorReportKind kind,
    Object error, {
    String? stackTrace,
    String? route,
  }) {
    reports.add((kind: kind, error: error, route: route));
  }
}
