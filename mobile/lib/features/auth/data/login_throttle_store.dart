import 'dart:convert';

import 'package:mister/features/auth/domain/login_throttle.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// مخزن حالة خنق الدخول على الجهاز — نظير localStorage في الويب
/// (`teacher-app-login-throttle-v1` بنفس المفتاح وشكل JSON).
/// ليست جلسة ولا سرًّا: عدّادات فشل لكل بريد، فتعيش في
/// SharedPreferences كتفضيل جهاز (لا المخزن الآمن).
/// كل قراءة/كتابة بلا أي نداء شبكة، وفشل التخزين لا يكسر الدخول:
/// القراءة الفاسدة = «لا خنق»، والكتابة الفاشلة تُبقي الخنق داخل
/// الجلسة فقط عبر الحالة المرجعة (مرآة الويب).
class LoginThrottleStore {
  LoginThrottleStore(this._prefs);

  final Future<SharedPreferences> _prefs;

  static const storageKey = 'teacher-app-login-throttle-v1';

  Future<Map<String, dynamic>> _readAll() async {
    try {
      final raw = (await _prefs).getString(storageKey);
      if (raw == null) return {};
      final parsed = jsonDecode(raw);
      if (parsed is! Map<String, dynamic>) return {};
      return parsed;
    } catch (_) {
      return {};
    }
  }

  Future<void> _writeAll(Map<String, dynamic> all) async {
    try {
      final prefs = await _prefs;
      if (all.isEmpty) {
        await prefs.remove(storageKey);
      } else {
        await prefs.setString(storageKey, jsonEncode(all));
      }
    } catch (_) {
      // تخزين ممتلئ/محظور: الخنق يبقى داخل الجلسة فقط.
    }
  }

  /// حالة بريد معيّن — منسيّة/فاسدة تعني «لا خنق».
  Future<LoginThrottleState> stateFor(String email, int nowMs) async {
    final entry = (await _readAll())[normalizeLoginEmail(email)];
    final state = LoginThrottleState.fromJson(entry);
    if (state == null) return LoginThrottleState.empty;
    return forgetStaleThrottle(state, nowMs);
  }

  /// حفظ فشل جديد لبريد وإرجاع حالته الجديدة.
  Future<LoginThrottleState> saveFailure(String email, int nowMs) async {
    final all = await _readAll();
    final key = normalizeLoginEmail(email);
    final current = LoginThrottleState.fromJson(all[key]);
    final next = recordLoginFailure(
      current == null
          ? LoginThrottleState.empty
          : forgetStaleThrottle(current, nowMs),
      nowMs,
    );
    all[key] = next.toJson();
    await _writeAll(all);
    return next;
  }

  /// النجاح يصفّر عدّاد البريد نهائيًا.
  Future<void> clear(String email) async {
    final all = await _readAll();
    all.remove(normalizeLoginEmail(email));
    await _writeAll(all);
  }
}
