/// أدوات CSV — مرآة `src/lib/csv.ts` في الويب حرفياً.
///
/// نفس قواعد الهروب ونفس تحييد حقن الصيغ ونفس فاصل الأسطر، حتى يخرج
/// الملف من التطبيق بنفس شكل الملف اللي بينزل من الويب.
library;

/// هروب CSV قياسي: اقتباس عند وجود فاصلة أو اقتباس أو سطر جديد،
/// ومضاعفة علامات الاقتباس.
///
/// + تحييد صيغ جداول البيانات: خلية نصية تبدأ بـ `=` أو `+` أو `-` أو
/// `@` قد ينفّذها Excel/Sheets كصيغة عند فتح الملف (Formula Injection)،
/// فتُسبَق بعلامة اقتباس علوية فتُعرَض كنص. الأرقام الصِّرفة (مثل `-50`)
/// تبقى كما هي حتى تظل قابلة للجمع حسابياً.
String csvEscape(Object? value) {
  if (value == null) return '';
  var s = value.toString();
  final startsLikeFormula = RegExp(r'^\s*[=+\-@]').hasMatch(s);
  final isPlainNumber = RegExp(r'^\s*[+-]?[\d.,]+$').hasMatch(s);
  if (startsLikeFormula && !isPlainNumber) s = "'$s";
  if (RegExp(r'[",\r\n]').hasMatch(s)) {
    return '"${s.replaceAll('"', '""')}"';
  }
  return s;
}

/// يبني نص CSV من ترويسة وصفوف، بفاصل أسطر `\r\n` كما الويب.
String toCsv(List<String> headers, List<List<Object?>> rows) {
  final lines = <String>[
    headers.map(csvEscape).join(','),
    for (final row in rows) row.map(csvEscape).join(','),
  ];
  return lines.join('\r\n');
}

/// علامة ترتيب البايتات (UTF-8 BOM) التي تُسبق بها الملفات المنزّلة حتى
/// يفتح Excel العربي النص سليماً بدل حروف مشوّهة.
const csvUtf8Bom = '\uFEFF';

/// المحتوى الجاهز للتنزيل/المشاركة: BOM ثم نص CSV.
String csvFileContent(List<String> headers, List<List<Object?>> rows) =>
    '$csvUtf8Bom${toCsv(headers, rows)}';
