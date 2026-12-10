import 'dart:async';

import 'package:mister/core/error/app_error.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// ترجمة أخطاء Supabase المركزية — عقود F1-T1 v1.1 (§5).
/// كل خطأ خادم/شبكة يتحول هنا إلى AppError بمفتاح ARB؛ النص الخام
/// لا يغادر هذه الطبقة أبدًا (يُسجَّل للتشخيص فقط عبر errorReporter لاحقًا).
AppError mapSupabaseError(Object error) {
  if (error is AppError) return error;

  // انقضاء مهلة الشبكة (سياسة NetworkPolicy — إصلاح OFF-02):
  // فحص نوع صريح لا اسم runtimeType — أسماء الأنواع تُطمس في
  // بناءات الويب المصغّرة فلا يُعوَّل على مطابقة الاسم تحت.
  if (error is TimeoutException) return AppError.timeout();

  if (error is PostgrestException) {
    // علامة حاجز نقل الحصة للماضي (trigger ‏0083 — MR-D20): الكود
    // 23514 وحده لا يميّزها، فتُقرأ العلامة من الرسالة كـ `classifyError`
    // في الويب وتُعرض برسالتها المصممة لا بالخطأ العام.
    if (error.message.contains('session_move_to_past')) {
      return const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'schedule_move_past_date_error',
      );
    }
    return AppError.fromPostgresCode(error.code ?? '');
  }

  if (error is AuthException) {
    final msg = error.message.toLowerCase();
    if (msg.contains('invalid login credentials')) {
      return const AppError(
          kind: AppErrorKind.auth, arbKey: 'auth_invalid_credentials',);
    }
    if (msg.contains('email not confirmed')) {
      return const AppError(
          kind: AppErrorKind.auth, arbKey: 'auth_email_not_confirmed',);
    }
    if (msg.contains('rate limit') || msg.contains('too many')) {
      return const AppError(
          kind: AppErrorKind.auth, arbKey: 'auth_too_many_attempts',);
    }
    if (msg.contains('session') &&
        (msg.contains('expired') || msg.contains('invalid'))) {
      return const AppError(
          kind: AppErrorKind.auth, arbKey: 'common_session_expired',);
    }
    // أخطاء مسار الهاتف/OTP (F3-T14 — §9-11-ب): مرآة
    // translateAuthError في الويب (features/auth/api.ts) بنفس
    // الترتيب — صيغة الرقم، كود غير صحيح، كود منتهٍ، فشل الإرسال
    // عبر الـ Hook، رقم غير مربوط بأي حساب.
    if (msg.contains('invalid phone number') ||
        msg.contains('phone number format')) {
      return const AppError(
          kind: AppErrorKind.auth, arbKey: 'auth_err_invalid_phone',);
    }
    if (msg.contains('expired or is invalid')) {
      return const AppError(
          kind: AppErrorKind.auth, arbKey: 'auth_err_otp_invalid',);
    }
    if (msg.contains('token has expired') || msg.contains('otp expired')) {
      return const AppError(
          kind: AppErrorKind.auth, arbKey: 'auth_err_otp_expired',);
    }
    if (msg.contains('sending') && msg.contains('sms')) {
      return const AppError(
          kind: AppErrorKind.auth, arbKey: 'auth_err_otp_send_failed',);
    }
    if (msg.contains('signups not allowed')) {
      return const AppError(
          kind: AppErrorKind.auth, arbKey: 'auth_err_phone_not_linked',);
    }
    return const AppError(
        kind: AppErrorKind.auth, arbKey: 'common_unexpected_error',);
  }

  if (error is StorageException) {
    return AppError.unknown();
  }

  // أخطاء استدعاء Edge Function: بلا رد أصلًا (رمز 0) = شبكة؛
  // وأي رمز غير ذلك بلا ترجمة خاصة هنا = عام — والمتصلون الذين
  // يحتاجون الرمز/الكود (مثل المساعد) يقرؤونهما من النتيجة مباشرةً
  // لأن `invokeFunction` لا يرمي على رمز HTTP.
  if (error is FunctionException) {
    if (error.status == 0) return AppError.network();
    return AppError.unknown();
  }

  // أخطاء شبكة/نقل (SocketException وغيرها من طبقة http) — بلا نص خام.
  final name = error.runtimeType.toString();
  if (name.contains('Socket') ||
      name.contains('ClientException') ||
      name.contains('Network')) {
    return AppError.network();
  }
  if (name.contains('Timeout')) {
    return AppError.timeout();
  }

  return AppError.unknown();
}
