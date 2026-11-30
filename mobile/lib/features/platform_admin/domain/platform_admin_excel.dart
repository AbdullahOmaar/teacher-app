import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_core_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_excel_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_panel_models.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_labels.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_phone.dart';
import 'package:mister/l10n/app_localizations.dart';

/// منطق Excel النقي لأدمن المنصة — عقود §9-4 v3.9.
/// مرآة `platform-admin/excel.ts` حرفيًا (بلا انتقاؤ ملفات ولا تنزيل
/// ولا كتابة xlsx — تلك واجهة F3-T7).

/// حدود حماية — نفس حدود استيراد الطلاب حرفياً (5MB و1000 صف).
const int excelMaxFileBytes = 5 * 1024 * 1024;
const int excelMaxDataRows = 1000;

/// تعبير الدعوات نفسه المستعمل في التطبيق (`INVITE_EMAIL_RE`).
final RegExp inviteEmailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

/// نص خلية بمعنى JS (`String(value)`): الأرقام الصحيحة بلا `.0`
/// (خلية Excel الرقمية `1001234567` نصها `1001234567` لا
/// `1001234567.0`)؛ null ⇒ ''.
String _cellToString(Object? value) {
  if (value == null) return '';
  if (value is num) {
    if (value == value.truncateToDouble()) return value.truncate().toString();
    return value.toString();
  }
  return value.toString();
}

/// تطبيع رقم هاتف من خلية ملف: أرقام فقط + استعادة الصفر الأول
/// الذي يسقطه Excel عندما تكون الخلية رقمية (0100… تصبح 100…).
/// التخزين بصيغة 010… كما تُكتب يدوياً: بوابة 0057 تقارن الهاتف
/// مقصوصاً حرفياً، فأي تطبيع لـ E.164 كان سيكسر المطابقة.
/// (الأرقام العربية تُحذف هنا كما في الويب — `\D` ASCII فقط.)
String normalizeAllowlistPhone(Object? raw) {
  var d = _cellToString(raw).replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('0020')) {
    d = '0${d.substring(4)}';
  } else if (d.startsWith('20') && d.length == 12) {
    d = '0${d.substring(2)}';
  } else if (d.length == 10 && d.startsWith('1')) {
    d = '0$d';
  }
  return d;
}

/// بريد صالح؟ نفس تعبير الدعوات INVITE_EMAIL_RE المستعمل في التطبيق.
bool isValidAllowlistEmail(String value) =>
    inviteEmailRe.hasMatch(value.trim());

/// خريطة الترويسات — أسماء بديلة عربية/إنجليزية لكل حقل.
const Map<AllowlistImportField, List<String>> headerAliases = {
  AllowlistImportField.email: [
    'البريد الإلكتروني',
    'البريد الالكتروني',
    'الإيميل',
    'الايميل',
    'البريد',
    'email',
    'e-mail',
    'mail',
    'e-mail address',
    'email address',
  ],
  AllowlistImportField.phone: [
    'الموبايل',
    'الهاتف',
    'رقم الموبايل',
    'رقم الهاتف',
    'رقم الجوال',
    'الجوال',
    'phone',
    'mobile',
    'tel',
    'telephone',
    'phone number',
    'mobile number',
  ],
  AllowlistImportField.note: [
    'ملاحظة',
    'ملاحظات',
    'ملاحظه',
    'note',
    'notes',
    'remark',
    'remarks',
    'comment',
  ],
};

/// تطبيع ترويسة للمقارنة: قصّ، لاتيني صغير، إزالة علامات طرفية.
String normalizeHeader(Object? raw) => _cellToString(raw)
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'[#*_«»"]'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

final Map<String, AllowlistImportField> _aliasIndex = {
  for (final entry in headerAliases.entries)
    for (final alias in entry.value) normalizeHeader(alias): entry.key,
};

/// رسم خريطة الأعمدة تلقائياً: لكل عمود في الملف الحقل المطابق أو null
/// (يُتجاهل). أول عمود يفوز عند تنافس عمودين على نفس الحقل.
List<AllowlistImportField?> autoMapAllowlistHeaders(
  List<Object?> headers,
) {
  final used = <AllowlistImportField>{};
  return headers.map((h) {
    final field = _aliasIndex[normalizeHeader(h)];
    if (field == null || used.contains(field)) return null;
    used.add(field);
    return field;
  }).toList();
}

/// تحقق صف واحد بعد رسم الخريطة: البريد يُخزَّن بصيغة صغيرة، والهاتف
/// يُخزَّن كما كُتب مقصوصاً بعد استعادة صفره. صف بلا بريد ولا هاتف
/// صالحين مرفوض مع السبب — لا إدراج جزئي أبداً.
({
  bool ok,
  AllowlistRowEntry? entry,
  AllowlistRowInvalidReason? reason,
}) validateAllowlistRow(
  List<Object?> cells,
  List<AllowlistImportField?> mapping,
) {
  String? email;
  String? phone;
  String? note;
  for (var i = 0; i < mapping.length; i++) {
    final field = mapping[i];
    if (field == null) continue;
    final raw = i < cells.length ? cells[i] : null;
    final text = _cellToString(raw).trim();
    if (field == AllowlistImportField.email) {
      email = text.isEmpty ? null : text.toLowerCase();
    }
    if (field == AllowlistImportField.phone) {
      phone = text.isEmpty ? null : normalizeAllowlistPhone(text);
    }
    if (field == AllowlistImportField.note) {
      note = text.isEmpty ? null : text;
    }
  }
  if (email == null && phone == null) {
    return (ok: false, entry: null, reason: AllowlistRowInvalidReason.noContact);
  }
  if (email != null && !isValidAllowlistEmail(email)) {
    return (ok: false, entry: null, reason: AllowlistRowInvalidReason.badEmail);
  }
  if (phone != null && !isValidEgyptianMobile(phone)) {
    return (ok: false, entry: null, reason: AllowlistRowInvalidReason.badPhone);
  }
  return (
    ok: true,
    entry: AllowlistRowEntry(email: email, phone: phone, note: note),
    reason: null,
  );
}

/// تشغيل استيراد قائمة السماح صفاً صفاً — لا يرمي أبداً: كل صف ينتهي
/// بإحدى النتائج الأربع (مضاف / مكرر / غير صالح / فشل). المكرر
/// يُكتشف أولاً ضد القائمة الحالية وضد ما أُضيف في هذه الدفعة
/// نفسها (بريد بصيغة صغيرة، هاتف مقصوص)؛ وقيد التفرد في القاعدة
/// (lower(email) / phone) شبكة أمان لسباق إضافة موازٍ — خطأ 23505
/// يُصنَّف مكرراً لا فشلاً. الصفوف الفارغة تماماً تُتخطى بصمت.
/// أرقام الصفوف كما في الملف (الترويسات صف 1).
Future<AllowlistImportSummary> runAllowlistImport(
  ParsedAllowlistFile parsed,
  List<AllowlistEntry> existing,
  Future<void> Function({
    required String email,
    required String phone,
    required String note,
  }) addEntry,
) async {
  final mapping = autoMapAllowlistHeaders(parsed.headers);
  final seenEmails = {
    for (final e in existing)
      if ((e.email ?? '').trim().toLowerCase().isNotEmpty)
        (e.email ?? '').trim().toLowerCase(),
  };
  final seenPhones = {
    for (final e in existing)
      if ((e.phone ?? '').trim().isNotEmpty) (e.phone ?? '').trim(),
  };
  var added = 0;
  var duplicates = 0;
  var invalid = 0;
  var failed = 0;
  final details = <AllowlistImportDetail>[];
  for (var i = 0; i < parsed.rawRows.length; i++) {
    final cells = parsed.rawRows[i];
    final rowNo = i + 2;
    if (cells.every((c) => _cellToString(c).trim().isEmpty)) continue;
    final validated = validateAllowlistRow(cells, mapping);
    if (!validated.ok) {
      invalid += 1;
      details.add(
        AllowlistImportDetail(
          row: rowNo,
          status: AllowlistImportRowStatus.invalid,
          reason: validated.reason,
        ),
      );
      continue;
    }
    final entry = validated.entry!;
    final emailKey = entry.email ?? '';
    final phoneKey = entry.phone ?? '';
    if ((emailKey.isNotEmpty && seenEmails.contains(emailKey)) ||
        (phoneKey.isNotEmpty && seenPhones.contains(phoneKey))) {
      duplicates += 1;
      details.add(
        AllowlistImportDetail(
          row: rowNo,
          status: AllowlistImportRowStatus.duplicate,
          reason: 'duplicate',
        ),
      );
      continue;
    }
    try {
      await addEntry(
        email: entry.email ?? '',
        phone: entry.phone ?? '',
        note: entry.note ?? '',
      );
      added += 1;
      if (emailKey.isNotEmpty) seenEmails.add(emailKey);
      if (phoneKey.isNotEmpty) seenPhones.add(phoneKey);
    } catch (error) {
      if (error is AppError && error.postgresCode == '23505') {
        duplicates += 1;
        details.add(
          AllowlistImportDetail(
            row: rowNo,
            status: AllowlistImportRowStatus.duplicate,
            reason: 'duplicate',
          ),
        );
        if (emailKey.isNotEmpty) seenEmails.add(emailKey);
        if (phoneKey.isNotEmpty) seenPhones.add(phoneKey);
      } else {
        failed += 1;
        details.add(
          AllowlistImportDetail(
            row: rowNo,
            status: AllowlistImportRowStatus.failed,
            reason: 'failed',
          ),
        );
      }
    }
  }
  return AllowlistImportSummary(
    added: added,
    duplicates: duplicates,
    invalid: invalid,
    failed: failed,
    details: details,
  );
}

/// ختم تاريخ اليوم YYYY-MM-DD — محلي عمداً حتى تبقى الوحدة مغلقة.
String todayStamp([DateTime? now]) {
  final d = now ?? DateTime.now();
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '${d.year}-$m-$day';
}

/// تاريخ للعرض في التصدير — فارغ/غير صالح يظهر شرطة بدل Invalid Date.
/// تنسيق تاريخ للتصدير — مكافئ `toLocaleDateString('ar-EG')` في الويب
/// (`٣٠/١١/٢٠٢٦`: يوم/شهر/سنة بأرقام عربية مشرقية، بلا حشو) — فارغ/
/// غير صالح ⇒ `—` (الويب). **بلا `DateFormat` عمدًا** (درس F2-T6:
/// `DateFormat` يرمي في اختبارات الوحدة لأن بيانات locale غير
/// مهيأة خارج الويدجت؛ والتنسيق اليدوي هنا حتمي ومطابق للمخرجات).
String formatExportDate(String value) {
  if (value.isEmpty) return '—';
  final parsed = DateTime.tryParse(value);
  if (parsed == null) return '—';
  return '${_toArabicIndic(parsed.day)}/${_toArabicIndic(parsed.month)}/${_toArabicIndic(parsed.year)}';
}

const String _arabicIndicDigits = '٠١٢٣٤٥٦٧٨٩';

String _toArabicIndic(int value) => value.toString().replaceAllMapped(
      RegExp('[0-9]'),
      (match) => _arabicIndicDigits[int.parse(match.group(0)!)],
    );

/// صفوف تصدير مساحات العمل (نقية وقابلة للاختبار): الترويسات ثم صف
/// لكل مساحة من البيانات التي يراها الأدمن أصلاً — بلا أي قراءة
/// خادمية جديدة. تواريخ العرض نصوص عربية منسقة، لا خلايا تاريخ.
({List<String> headers, List<List<Object>> rows}) buildWorkspacesXlsxRows(
  List<PlatformWorkspace> workspaces,
  AppLocalizations l10n,
) {
  final headers = [
    l10n.platform_admin_excel_col_name,
    l10n.platform_admin_excel_col_email,
    l10n.platform_admin_excel_col_plan,
    l10n.platform_admin_excel_col_status,
    l10n.platform_admin_excel_col_students,
    l10n.platform_admin_excel_col_last_activity,
    l10n.platform_admin_excel_col_created,
  ];
  final rows = workspaces
      .map<List<Object>>(
        (w) => [
          w.displayName,
          w.ownerEmail,
          planLabel(l10n, w.planSlug),
          w.accountActivated
              ? l10n.platform_admin_status_activated
              : l10n.platform_admin_status_deactivated,
          w.studentsCount,
          w.lastActivityAt == null
              ? l10n.platform_admin_no_activity
              : formatExportDate(w.lastActivityAt!),
          formatExportDate(w.createdAt),
        ],
      )
      .toList();
  return (headers: headers, rows: rows);
}

/// ترويسات قالب استيراد قائمة السماح المتفق عليها — بلا صف مثال
/// عمداً: أي صف مثال ببريد صالح الشكل كان سيُستورَد كصف سماح
/// حقيقي يفتح التسجيل لصاحبه.
List<String> allowlistTemplateHeaders(AppLocalizations l10n) => [
      l10n.platform_admin_excel_template_col_email,
      l10n.platform_admin_excel_template_col_phone,
      l10n.platform_admin_excel_template_col_note,
    ];
