import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/features/students/domain/models/bulk_import.dart';
import 'package:mister/features/students/import/domain/import_logic.dart';
import 'package:mister/l10n/app_localizations.dart';

/// تسمية حقل استيراد مترجمة (لعرض خريطة الأعمدة وسبب الصيغة).
String importFieldLabel(AppLocalizations l10n, ImportField field) =>
    switch (field) {
      ImportField.name => l10n.students_imp_field_name,
      ImportField.code => l10n.students_imp_field_code,
      ImportField.grade => l10n.students_imp_field_grade,
      ImportField.school => l10n.students_imp_field_school,
      ImportField.phone => l10n.students_imp_field_phone,
      ImportField.guardianName => l10n.students_imp_field_guardian_name,
      ImportField.guardianPhone => l10n.students_imp_field_guardian_phone,
      ImportField.groupName => l10n.students_imp_field_group_name,
      ImportField.levelNote => l10n.students_imp_field_level_note,
      ImportField.priceOverride => l10n.students_imp_field_price_override,
    };

/// ترجمة سبب استيراد (مفتاح ARB + وسائط) لنص عرض — كل مفاتيح
/// مسارات الاستيراد معروفة هنا؛ وما عداها (علامات `arb:` من
/// أخطاء الطبقة) يمرّ عبر خريطة AppError المركزية، وسقوطها
/// الأخير هو الاحتياطي العام — لا نص خام أبدًا.
String localizeImportReason(AppLocalizations l10n, ImportReason reason) {
  String s(String key) => reason.args[key]?.toString() ?? '';
  int i(String key) => reason.args[key] is int
      ? reason.args[key] as int
      : int.tryParse(s(key)) ?? 0;
  return switch (reason.arbKey) {
    'students_imp_reason_formula_cell' => l10n.students_imp_reason_formula_cell(
        reason.args['field'] is ImportField
            ? importFieldLabel(l10n, reason.args['field'] as ImportField)
            : s('field'),
        s('value'),
      ),
    'students_imp_reason_name_empty' => l10n.students_imp_reason_name_empty,
    'students_imp_reason_phone_arabic_digits' =>
      l10n.students_imp_reason_phone_arabic_digits(s('phone')),
    'students_imp_reason_guardian_phone_arabic_digits' =>
      l10n.students_imp_reason_guardian_phone_arabic_digits(s('phone')),
    'students_imp_reason_price_arabic_digits' =>
      l10n.students_imp_reason_price_arabic_digits(s('price')),
    'students_imp_reason_price_invalid' =>
      l10n.students_imp_reason_price_invalid(s('price')),
    'students_imp_reason_phone_invalid' =>
      l10n.students_imp_reason_phone_invalid(s('phone')),
    'students_imp_reason_guardian_phone_invalid' =>
      l10n.students_imp_reason_guardian_phone_invalid(s('phone')),
    'students_imp_reason_code_exists' =>
      l10n.students_imp_reason_code_exists(s('code')),
    'students_imp_reason_phone_exists' =>
      l10n.students_imp_reason_phone_exists(s('phone')),
    'students_imp_reason_dup_code_in_file' =>
      l10n.students_imp_reason_dup_code_in_file(s('row')),
    'students_imp_reason_dup_phone_in_file' =>
      l10n.students_imp_reason_dup_phone_in_file(s('row')),
    'students_imp_reason_name_exists' =>
      l10n.students_imp_reason_name_exists(s('name')),
    'students_imp_reason_dup_name_in_file' =>
      l10n.students_imp_reason_dup_name_in_file(s('row')),
    'students_import_example_row_reason' =>
      l10n.students_import_example_row_reason,
    'students_imp_api_add_failed' => l10n.students_imp_api_add_failed,
    'settings_settings_api_add_failed' => l10n.settings_settings_api_add_failed,
    'settings_usage_limit_students_reached' =>
      l10n.settings_usage_limit_students_reached,
    'students_enroll_group_full' =>
      l10n.students_enroll_group_full(i('capacity')),
    'students_enroll_group_archived' =>
      l10n.students_enroll_group_archived(s('name')),
    'students_form_phone_error' => l10n.students_form_phone_error,
    'students_form_guardian_phone_error' =>
      l10n.students_form_guardian_phone_error,
    'students_form_name_required' => l10n.students_form_name_required,
    'assistant_err_forbidden' => l10n.assistant_err_forbidden,
    'students_enroll_error' => l10n.students_enroll_error,
    'students_import_error_fallback' => l10n.students_import_error_fallback,
    'students_import_parse_error_fallback' =>
      l10n.students_import_parse_error_fallback,
    'students_imp_file_too_large' => l10n.students_imp_file_too_large,
    'students_imp_file_unsupported' => l10n.students_imp_file_unsupported,
    'students_imp_file_unreadable' => l10n.students_imp_file_unreadable,
    'students_imp_file_no_sheet' => l10n.students_imp_file_no_sheet,
    'students_imp_file_no_headers' => l10n.students_imp_file_no_headers,
    'students_imp_file_too_many_rows' =>
      l10n.students_imp_file_too_many_rows(i('count'), s('max')),
    _ => localizeAppError(
        l10n,
        AppError(kind: AppErrorKind.unknown, arbKey: reason.arbKey),
      ),
  };
}
