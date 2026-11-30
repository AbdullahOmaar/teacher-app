import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';

/// نماذج Excel النقية لأدمن المنصة — عقود §9-4 v3.9.
/// مرآة `platform-admin/excel.ts` (منطق نقي — بلا انتقاؤ ملفات).

/// ملف سماح محلَّل (ترويسات + صفوف خام) — قراءة الملف نفسه (xlsx/
/// csv) واجهة (F3-T7)، لا طبقة بيانات.
class ParsedAllowlistFile {
  const ParsedAllowlistFile({
    required this.fileName,
    required this.headers,
    required this.rawRows,
  });

  final String fileName;

  /// صف الترويسات كما في الملف (نصوص).
  final List<String> headers;

  /// صفوف البيانات الخام بعد الترويسات — كل صف مصفوفة خلايا.
  final List<List<Object?>> rawRows;
}

/// صف سماح جاهز للإدراج — البريد بصيغة صغيرة، الهاتف كما كُتب مقصوصاً.
class AllowlistRowEntry {
  const AllowlistRowEntry({
    required this.email,
    required this.phone,
    required this.note,
  });

  final String? email;
  final String? phone;
  final String? note;
}

/// نتيجة صف واحد غير مضاف — الصفوف المضافة لا تُسرد (الملخص يكفيها).
class AllowlistImportDetail {
  const AllowlistImportDetail({
    required this.row,
    required this.status,
    required this.reason,
  });

  /// رقم الصف في الملف (الترويسات صف 1).
  final int row;
  final AllowlistImportRowStatus status;
  final Object? reason;
}

/// ملخص تشغيل استيراد قائمة السماح.
class AllowlistImportSummary {
  const AllowlistImportSummary({
    required this.added,
    required this.duplicates,
    required this.invalid,
    required this.failed,
    required this.details,
  });

  const AllowlistImportSummary.empty()
      : added = 0,
        duplicates = 0,
        invalid = 0,
        failed = 0,
        details = const [];

  final int added;
  final int duplicates;
  final int invalid;
  final int failed;
  final List<AllowlistImportDetail> details;
}
