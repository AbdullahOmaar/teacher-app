import 'package:mister/core/error/supabase_error_mapper.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// بريد الحساب التجريبي المشترك — نظير `DEMO_EMAIL` في الويب
/// (0081 — قفل التكاملات).
const demoEmail = 'demo@teacher-app.com';

/// هل هذا البريد هو الحساب التجريبي المشترك؟ (0081 — نظير
/// `isDemoEmail` في الويب).
bool isDemoEmail(String? email) => email == demoEmail;

/// بوابة GoTrue الضيقة — تُعزل المصادقة عن بقية طبقة البيانات لتُختبَر
/// بوهمي، وكل أخطائها تخرج AppError بمفتاح ARB (عقود §5).
abstract class AuthGateway {
  Future<void> signInWithPassword({required String email, required String password});
  Future<void> signOut();
  Future<void> resetPasswordForEmail(String email);

  /// true عند وجود جلسة، false عند غيابها/انتهائها.
  Stream<bool> get authStateChanges;
  String? get currentUserId;

  /// بريد المستخدم الحالي من جلسة Auth (null = لا جلسة) — لكشف
  /// حساب الديمو (`isDemoEmail`)؛ نظير `user.email` في الويب.
  String? get currentUserEmail;

  /// تاريخ إنشاء حساب المستخدم الحالي (null = لا جلسة/بلا
  /// تاريخ) — لنافذة سماح الحساب الجديد 45ث (§9-9 v3.4 —
  /// `useCurrentTeacher` يقرأ `user.created_at`)؛ نظير
  /// `user.created_at` في الويب.
  DateTime? get currentUserCreatedAt;
}

/// تنفيذ Supabase — نظير features/auth/api.ts في الويب (GoTrue، PKCE).
class SupabaseAuthGateway implements AuthGateway {
  SupabaseAuthGateway(this._auth);

  final GoTrueClient _auth;

  @override
  Future<void> signInWithPassword({required String email, required String password}) async {
    try {
      await _auth.signInWithPassword(email: email, password: password);
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<void> resetPasswordForEmail(String email) async {
    try {
      await _auth.resetPasswordForEmail(email);
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Stream<bool> get authStateChanges =>
      _auth.onAuthStateChange.map((data) => data.session != null);

  @override
  String? get currentUserId => _auth.currentUser?.id;

  @override
  String? get currentUserEmail => _auth.currentUser?.email;

  @override
  DateTime? get currentUserCreatedAt {
    final raw = _auth.currentUser?.createdAt;
    if (raw == null) return null;
    return DateTime.tryParse(raw);
  }
}
