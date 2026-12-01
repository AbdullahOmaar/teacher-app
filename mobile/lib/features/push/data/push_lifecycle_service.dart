import 'dart:async';

import 'package:mister/core/config/feature_flags.dart';
import 'package:mister/features/push/data/push_token_repository.dart';

/// ربط دورة حياة Push بالجلسة (F3-T13 — عقود v3.10 §9-11-أ):
/// تسجيل توكن الجهاز بعد الدخول/استئناف الجلسة، وإلغاؤه عند الخروج،
/// وإعادة التسجيل عند تجديد التوكن من FCM.
///
/// محكوم بعلم [FeatureFlags.pushNotifications] مثل الريبو نفسه:
/// مطفأ = لا اشتراكات ولا أي نداء — والمصانع الكسولة للريبو ولبث
/// الجلسة لا تُستدعى أصلًا، فبناء الخدمة في جذر التطبيق آمن حتى بلا
/// إعدادات بيئة (بناء دخاني/اختبارات) وبلا أي أثر جانبي.
///
/// أخطاء التسجيل في الخلفية best-effort: مصيرها الموثّق هو الإسقاط
/// مع إعادة المحاولة التلقائية عند حدث الدخول/التجديد التالي — لا
/// خطأ خام يصل للمستخدم من حلقة صامتة (ميثاق الجودة — بند الكراشات).
class PushLifecycleService {
  PushLifecycleService({
    required PushTokenRepository Function() repository,
    required Stream<bool> Function() authStateChanges,
    bool? enabled,
  })  : _repositoryFactory = repository,
        _authStateChangesFactory = authStateChanges,
        _enabled = enabled ?? FeatureFlags.pushNotifications {
    if (!_enabled) return;
    _authSub = _authStateChangesFactory().listen(
      _onAuthChanged,
      onError: _ignoreStreamError,
    );
    _refreshSub = _repository.tokenRefreshes.listen(
      (_) {
        if (_signedIn) _register();
      },
      onError: _ignoreStreamError,
    );
  }

  final PushTokenRepository Function() _repositoryFactory;
  final Stream<bool> Function() _authStateChangesFactory;
  final bool _enabled;

  late final PushTokenRepository _repository = _repositoryFactory();

  StreamSubscription<bool>? _authSub;
  StreamSubscription<String>? _refreshSub;
  bool _signedIn = false;

  void _onAuthChanged(bool signedIn) {
    _signedIn = signedIn;
    if (signedIn) {
      _register();
    } else {
      _unregister();
    }
  }

  Future<void> _register() async {
    try {
      await _repository.registerCurrentDevice();
    } catch (_) {
      return; // انظر توثيق الفئة: إسقاط موثّق + إعادة تلقائية.
    }
  }

  Future<void> _unregister() async {
    try {
      await _repository.unregisterCurrentDevice();
    } catch (_) {
      return; // نفس مصير _register الموثّق في توثيق الفئة.
    }
  }

  static void _ignoreStreamError(Object _) {
    // بثّا الجلسة والتوكن مصادر نظام؛ خطأ عابر في أيٍّ منهما لا يُسقط
    // الخدمة ولا يصل للمستخدم — الاشتراك يبقى حيًّا للحدث التالي.
  }

  void dispose() {
    _authSub?.cancel();
    _refreshSub?.cancel();
  }
}
