import 'package:mister/features/enrol/domain/enrol_models.dart';

/// عقد §9-7 — رابط التسجيل/الحجز (F3-T9).
///
/// مرآة `src/features/enrol/api.ts` حرفيًا: القراءة (null إن لم
/// يوجد) + التوليد (upsert على `teacher_id` — الرابط القديم
/// يتوقف فورًا) + التفعيل/الإيقاف. الرمز الخام يُحفَظ في
/// token_plain عند التوليد (0111) فتقرأه القراءة ويبقى الرابط
/// ظاهرًا دائمًا للمالك؛ صفوف ما قبل 0111 بلا رمز محفوظ (D3).
abstract interface class EnrolRepository {
  Future<EnrolmentLink?> myLink(String teacherId);
  Future<GeneratedEnrolmentLink> generateLink(String teacherId);
  Future<void> setEnabled(String teacherId, bool enabled);
}
