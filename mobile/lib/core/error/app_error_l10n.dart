import 'package:mister/core/error/app_error.dart';
import 'package:mister/l10n/app_localizations.dart';

/// ترجمة AppError لعرضه — الواجهة لا ترى إلا نص مفتاح ARB (عقود §5).
/// أي مفتاح غير معروف هنا يسقط للاحتياطي الوحيد `common_unexpected_error`.
String localizeAppError(AppLocalizations l10n, AppError error) {
  return switch (error.arbKey) {
    'common_network_error' => l10n.common_network_error,
    'common_timeout' => l10n.common_timeout,
    'common_duplicate_entry' => l10n.common_duplicate_entry,
    'common_no_permission' => l10n.common_no_permission,
    'common_delete_blocked_by_links' => l10n.common_delete_blocked_by_links,
    'common_session_expired' => l10n.common_session_expired,
    // F1-T5 — مفاتيح أخطاء الدخول (يرميها mapSupabaseError وكانت
    // تسقط للاحتياطي العام — درس F2-T4): بيانات خاطئة / بريد غير
    // مؤكد / محاولات كثيرة تُعرض برسائلها المصممة في شاشة الدخول.
    'auth_invalid_credentials' => l10n.auth_invalid_credentials,
    'auth_email_not_confirmed' => l10n.auth_email_not_confirmed,
    'auth_too_many_attempts' => l10n.auth_too_many_attempts,
    'auth_err_google_failed' => l10n.auth_err_google_failed,
    'auth_err_google_not_enabled' => l10n.auth_err_google_not_enabled,
    'auth_sign_up_failed' => l10n.auth_sign_up_failed,
    // F1-T7 — حصة الرابط غير موجودة (شاشة الحضور تتفرع على
    // المفتاح نفسه لعرض حالتها المصممة).
    // مطابقة تفاصيل التقييم 2026-12-10 — تحقق بنك الأسئلة.
    'grades_builder_text_required' => l10n.grades_builder_text_required,
    'grades_builder_points_invalid' => l10n.grades_builder_points_invalid,
    'attendance_param_session_missing' =>
      l10n.attendance_param_session_missing,
    'attendance_sync_failed_error' => l10n.attendance_sync_failed_error,
    'attendance_sync_pending_error' => l10n.attendance_sync_pending_error,
    // F2-T4 — مفاتيح تحقق الإعدادات (موجودة في ARB من فيز 1،
    // وكانت تسقط للاحتياطي العام لأن الخريطة لم تغطّها).
    'settings_settings_api_wa_template_empty' =>
      l10n.settings_settings_api_wa_template_empty,
    'settings_settings_api_centre_share_range' =>
      l10n.settings_settings_api_centre_share_range,
    'settings_settings_api_reminder_invalid' =>
      l10n.settings_settings_api_reminder_invalid,
    'settings_settings_api_theme_invalid' =>
      l10n.settings_settings_api_theme_invalid,
    'settings_settings_api_brand_name_too_long' =>
      l10n.settings_settings_api_brand_name_too_long,
    'settings_settings_api_accent_invalid' =>
      l10n.settings_settings_api_accent_invalid,
    'settings_settings_api_logo_path_invalid' =>
      l10n.settings_settings_api_logo_path_invalid,
    'settings_settings_api_digest_time_invalid' =>
      l10n.settings_settings_api_digest_time_invalid,
    'settings_settings_api_print_font_invalid' =>
      l10n.settings_settings_api_print_font_invalid,
    // البوابات والامتحانات (F2-T5a/F2-T5b — عقود v2.1 §8-5): كل خطأ
    // عمل يُعرض بمفتاحه لا بالاحتياطي العام.
    'portal_account_password_problem' =>
        l10n.portal_account_password_problem,
    'portal_login_error' => l10n.portal_login_error,
    'portal_login_multiple_error' => l10n.portal_login_multiple_error,
    'portal_login_generic_error' => l10n.portal_login_generic_error,
    'portal_claim_error' => l10n.portal_claim_error,
    'portal_change_password_error' => l10n.portal_change_password_error,
    'portal_link_invalid_error' => l10n.portal_link_invalid_error,
    'portal_no_guardian_phone_error' => l10n.portal_no_guardian_phone_error,
    'portal_proof_error_section_disabled' =>
      l10n.portal_proof_error_section_disabled,
    'portal_proof_error_too_many' => l10n.portal_proof_error_too_many,
    'portal_proof_error_invalid_amount' =>
      l10n.portal_proof_error_invalid_amount,
    'portal_proof_error_invalid_method' =>
      l10n.portal_proof_error_invalid_method,
    'portal_proof_error_invalid_file_type' =>
      l10n.portal_proof_error_invalid_file_type,
    'portal_proof_error_too_large' => l10n.portal_proof_error_too_large,
    'portal_proof_error_upload_failed' =>
      l10n.portal_proof_error_upload_failed,
    'portal_proof_error_generic' => l10n.portal_proof_error_generic,
    'exam_error_account_session' => l10n.exam_error_account_session,
    'exam_error_student_account' => l10n.exam_error_student_account,
    'exam_error_invalid' => l10n.exam_error_invalid,
    'exam_error_not_published' => l10n.exam_error_not_published,
    'exam_error_not_started' => l10n.exam_error_not_started,
    'exam_error_window_closed' => l10n.exam_error_window_closed,
    'exam_error_too_many_attempts' => l10n.exam_error_too_many_attempts,
    'exam_error_code_not_found' => l10n.exam_error_code_not_found,
    'exam_error_not_in_group' => l10n.exam_error_not_in_group,
    'exam_error_paused' => l10n.exam_error_paused,
    'exam_error_attempt_limit' => l10n.exam_error_attempt_limit,
    'exam_error_no_questions' => l10n.exam_error_no_questions,
    'exam_error_time_expired' => l10n.exam_error_time_expired,
    'exam_error_generic' => l10n.exam_error_generic,
    // F2-T6 — مفاتيح أخطاء النسخ الاحتياطي والتصدير.
    'settings_backup_create_failed' => l10n.settings_backup_create_failed,
    // مفاتيح تحقق النسخ (F3-T3 — بلا بارامترات؛ الثلاثة ذات البارامترات
    // تُحلّ في `localizeBackupValidationError`): كانت تسقط للاحتياطي
    // العام لأن الخريطة لم تغطّها (درس F2-T4).
    'settings_settings_api_backup_not_json' =>
      l10n.settings_settings_api_backup_not_json,
    'settings_settings_api_backup_bad_structure' =>
      l10n.settings_settings_api_backup_bad_structure,
    'settings_settings_api_backup_legacy_format' =>
      l10n.settings_settings_api_backup_legacy_format,
    'settings_settings_api_backup_unknown_format' =>
      l10n.settings_settings_api_backup_unknown_format,
    'settings_settings_api_backup_version_missing' =>
      l10n.settings_settings_api_backup_version_missing,
    'settings_settings_api_backup_data_missing' =>
      l10n.settings_settings_api_backup_data_missing,
    'settings_settings_api_backup_settings_invalid' =>
      l10n.settings_settings_api_backup_settings_invalid,
    'settings_settings_api_backup_empty' =>
      l10n.settings_settings_api_backup_empty,
    // فشل الاستيراد الكلي (F3-T3 — عقود §8): مفتاح `importJson`
    // عند فشل التنفيذ لا التحقق.
    'settings_import_failed' => l10n.settings_import_failed,
    'settings_export_create_failed' => l10n.settings_export_create_failed,
    // F3-T2 — مفاتيح أخطاء المساعد الشغال (عقود v3.1 §9-1) +
    // حفظ المفتاح — بلا احتياطي عام لأي خطأ مساعد.
    'assistant_err_disabled' => l10n.assistant_err_disabled,
    'assistant_err_no_key' => l10n.assistant_err_no_key,
    'assistant_err_ai_limit' => l10n.assistant_err_ai_limit,
    'assistant_err_session' => l10n.assistant_err_session,
    'assistant_err_forbidden' => l10n.assistant_err_forbidden,
    'assistant_err_conflict' => l10n.assistant_err_conflict,
    'assistant_err_provider' => l10n.assistant_err_provider,
    'assistant_err_service' => l10n.assistant_err_service,
    'assistant_err_network' => l10n.assistant_err_network,
    'assistant_key_save_failed' => l10n.assistant_key_save_failed,
    // F3-T5 — مفاتيح تحقق الصفحة العامة (عقود v3.3 §9-3): كل خطأ
    // تحقق/حفظ يُعرض بمفتاحه لا بالاحتياطي العام (درس F2-T4).
    'profile_err_slug_invalid' => l10n.profile_err_slug_invalid,
    'profile_err_slug_taken' => l10n.profile_err_slug_taken,
    'profile_err_slug_reserved' => l10n.profile_err_slug_reserved,
    'profile_err_url_invalid' => l10n.profile_err_url_invalid,
    'profile_err_title_required' => l10n.profile_err_title_required,
    'profile_err_body_required' => l10n.profile_err_body_required,
    'profile_err_save_generic' => l10n.profile_err_save_generic,
    // F3-T10 — مفاتيح أخطاء الفريق (عقود v3.6 §9-8): ترميها
    // `TeamRepositoryImpl` عند تعيين 23503/23505 والفحوصات
    // الودودة — تُعرض بمفتاحها لا بالاحتياطي العام (درس F2-T4).
    'auth_auth_api_assistant_id_not_found' =>
        l10n.auth_auth_api_assistant_id_not_found,
    'auth_auth_api_assistant_already_added' =>
        l10n.auth_auth_api_assistant_already_added,
    'auth_auth_api_invite_email_invalid' =>
        l10n.auth_auth_api_invite_email_invalid,
    'auth_auth_api_assistant_already_member' =>
        l10n.auth_auth_api_assistant_already_member,
    'auth_auth_api_invite_pending_long' =>
        l10n.auth_auth_api_invite_pending_long,
    'auth_auth_api_invite_pending_short' =>
        l10n.auth_auth_api_invite_pending_short,
    // الفحوصات الودودة قبل الإرسال في شاشة الفريق — مفاتيح بلا
    // بارامترات تُعرض بمفتاحها (نمط مفاتيح تحقق الإعدادات أعلاه).
    // `settings_team_limit_reached` مستثناة عمدًا: لها بارامتر
    // `{limit}` فتُحلّ في الـView نفسها من الحدّ المحمّل.
    'settings_email_invite_invalid' => l10n.settings_email_invite_invalid,
    'settings_email_invite_own' => l10n.settings_email_invite_own,
    'settings_invite_invalid_id' => l10n.settings_invite_invalid_id,
    'settings_invite_own_id' => l10n.settings_invite_own_id,
    // F3-T5 — غياب مخطط الملف العام (تعيين PGRST202/42883 +
    // PGRST205/42P01 في طبقة البيانات — F3-T4): يُعرض نص «قريبًا»
    // المصمم لا خطأ خام.
    'common_schema_missing' => l10n.common_schema_missing,
    // F3-T9 — مفاتيح أخطاء الملاحظات الواردة + رابط التسجيل
    // (عقود v3.0 §9-6/§9-7): تُعرض بمفتاحها لا بالاحتياطي العام.
    'feedback_list_error' => l10n.feedback_list_error,
    'feedback_status_error' => l10n.feedback_status_error,
    // F3-T9 — خطأ الإرسال (عقود v3.8 §9-6): كما في القائمة/الحالة.
    'feedback_send_error' => l10n.feedback_send_error,
    // PAR-03 — مفتاحا تحقق موبايلات الطالب عند الحفظ (مرآة
    // students.formPhoneError/formGuardianPhoneError في الويب):
    // ترميهما طبقة بيانات الطلاب قبل أي كتابة، فيُعرضان بمفتاحهما
    // لا بالاحتياطي العام (درس F2-T4).
    'students_form_phone_error' => l10n.students_form_phone_error,
    'students_form_guardian_phone_error' =>
      l10n.students_form_guardian_phone_error,
    'enrol_card_create_error' => l10n.enrol_card_create_error,
    'enrol_card_toggle_error' => l10n.enrol_card_toggle_error,
    'enrol_no_origin' => l10n.enrol_no_origin,
    // مزامنة /reset-password (2026-12-10) — مفاتيح مسار الاستعادة
    // تُعرض برسائلها المصممة لا بالاحتياطي العام (درس F2-T4).
    'auth_reset_link_invalid' => l10n.auth_reset_link_invalid,
    'auth_password_too_short' => l10n.auth_password_too_short,
    'auth_password_mismatch' => l10n.auth_password_mismatch,
    'auth_auth_api_same_password' => l10n.auth_auth_api_same_password,
    'auth_auth_api_weak_password' => l10n.auth_auth_api_weak_password,
    'auth_auth_api_invalid_email' => l10n.auth_auth_api_invalid_email,
    'auth_err_otp_invalid' => l10n.auth_err_otp_invalid,
    'auth_err_otp_expired' => l10n.auth_err_otp_expired,
    'auth_password_reset_failed' => l10n.auth_password_reset_failed,
    'auth_reset_failed' => l10n.auth_reset_failed,
    'auth_resend_failed' => l10n.auth_resend_failed,
    'auth_err_email_required' => l10n.auth_err_email_required,
    // مزامنة الفواتير 2026-12-10: أخطاء كتابات الفواتير بمفاتيحها.
    'invoices_api_error_payment_amount' =>
      l10n.invoices_api_error_payment_amount,
    'invoices_api_error_payment_amount_too_small' =>
      l10n.invoices_api_error_payment_amount_too_small,
    'invoices_api_error_payment_date_future' =>
      l10n.invoices_api_error_payment_date_future,
    'invoices_api_error_adjustment_reason' =>
      l10n.invoices_api_error_adjustment_reason,
    'invoices_api_error_discount_negative' =>
      l10n.invoices_api_error_discount_negative,
    'invoices_api_error_discount_invalid' =>
      l10n.invoices_api_error_discount_invalid,
    'invoices_api_error_discount_reason' =>
      l10n.invoices_api_error_discount_reason,
    'invoices_api_error_discount_exceeds_total' =>
      l10n.invoices_api_error_discount_exceeds_total,
    'invoices_api_void_has_payments' => l10n.invoices_api_void_has_payments,
    'invoices_api_void_already_voided' =>
      l10n.invoices_api_void_already_voided,
    'invoices_api_void_reason_required' =>
      l10n.invoices_api_void_reason_required,
    'invoices_api_void_invoice_not_found' =>
      l10n.invoices_api_void_invoice_not_found,
    'invoices_detail_void_invoice_error_toast' =>
      l10n.invoices_detail_void_invoice_error_toast,
    _ => l10n.common_unexpected_error,
  };
}

/// ترجمة مفتاح ARB مباشرة — لرسائل الشات وأخطاء الأوامر المخزنة
/// كمفتاح لا كـ AppError كامل (نفس جدول `localizeAppError`).
String localizeErrorKey(AppLocalizations l10n, String arbKey) {
  return localizeAppError(
    l10n,
    AppError(kind: AppErrorKind.unknown, arbKey: arbKey),
  );
}
