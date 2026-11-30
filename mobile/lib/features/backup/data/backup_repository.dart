import 'package:mister/features/backup/domain/models/backup.dart';
import 'package:mister/features/backup/domain/models/backup_import.dart';

/// واجهة النسخ الاحتياطي والتصدير — عقد فيز 2 v2.3 §8-7 حرفيًا
/// (الثلاث طرق الأولى نص العقد؛ والطريقتان الأخيرتان إضافتان
/// موثقتان أدناه — لا ينص عليهما العقد حرفيًا لكنه يطلبهما) +
/// الاستيراد — عقد فيز 3 v3.2 §9-2 (إضافة على §8-7).
///
/// ملاحظات التنفيذ الحقيقي (Supabase — عند طبقة البيانات لاحقًا
/// كما في باقي ريبو فيز 2):
/// - `exportJson` مرآة `fetchBackup`/`buildBackupDownload`: الصفوف
///   بأعمدة `BACKUP_TABLES` حرفيًا (لا `select('*')`)، وترتيب
///   `created_at` تصاعديًا، وجلب مُصفّح 1000 صف (`fetchPaged` في
///   الويب — حد PostgREST الافتراضي)؛
/// - `exportCsv` مرآة `buildCsvFile`/`CSV_BUILDERS`: صفوف كل نوع من
///   جداوله وعلاقاته كما في `apiExport.ts`، والترويسات المترجمة من
///   ARB (التنفيذ الحقيقي يحقن ترجمة اللغة الحالية عند بنائه)؛
/// - `isOwner` يُحلّ من عضوية المستخدم الحالي (`teacher_members` —
///   دور `owner`)؛ وقفل الواجهة عرضي فقط، والتنفيذ الحقيقي RLS
///   (جداول الإعدادات والمالية للمالك) كما في الويب.
abstract class BackupRepository {
  /// نسخة JSON كاملة (مرآة `buildBackupDownload`) — 28 جدولًا + صف
  /// الإعدادات. البناء نفسه لا يحدّث `last_export_at` — انظر
  /// `touchLastExportAt` أدناه.
  Future<BackupDownload> exportJson(String teacherId);

  /// تصدير CSV لنوع واحد — ملف كامل (ترويسات مترجمة + صفوف + BOM).
  /// البناء نفسه لا يحدّث `last_export_at` — انظر `touchLastExportAt`.
  Future<CsvDownload> exportCsv(String teacherId, CsvKind kind);

  /// آخر تصدير/نسخة ناجحة — null = لم يصدّر أبدًا.
  Future<DateTime?> lastExportAt(String teacherId);

  /// هل المستخدم الحالي مالك مساحة العمل (دور `owner`)؟ — إضافة
  /// خارج نص §8-7 لازمة لقفل «المالك فقط» الذي يفرضه العقد نفسه
  /// (§8-7: «الشاشة للمالك وحده»)؛ التنفيذ الوهمي مالك دائمًا.
  Future<bool> isOwner(String teacherId);

  /// الأثر الجانبي الموثق في §8-7 لـ `exportJson`/`exportCsv`:
  /// تحديث `last_export_at` للآن — مرآة `touchLastExportAt`
  /// (`apiSettings.ts`: ‏upsert‏ `{teacher_id, last_export_at}` على
  /// تعارض `teacher_id`). منفصل كطريقة حتى يستدعيه الفيوموديل
  /// **بعد نجاح المشاركة فقط** (مرآة `useDownloadBackup`/
  /// `useExportCsv`: بناء ← تنزيل ← لمس)؛ فالريبو لا يعرف إن
  /// كانت ورقة المشاركة وصلت للمستخدم أم أُلغيت — واللمس على
  /// البناء وحده كان سيطفئ تنبيه الـ30 يومًا بلا ملف في يد المستخدم.
  Future<void> touchLastExportAt(String teacherId);

  /// استيراد نسخة JSON (عقود فيز 3 v3.2 §9-2 — إضافة على §8-7):
  /// يعيد التحقق من النص داخليًا (`parseBackupJson`) ثم يستورد
  /// بالإضافة فقط — الصفوف الموجودة بنفس الهوية تُتخطى، لا حذف ولا
  /// استبدال؛ والإعدادات تُدمج بمسارها الخاص. ملف غير صالح ←
  /// `AppError` بمفتاح التحقق (`settings_settings_api_backup_*`).
  Future<BackupImportReport> importJson(String teacherId, String jsonText);
}
