import 'package:mister/features/enrol/domain/enrol_models.dart';

/// عقد §9-7 — رابط التسجيل/الحجز (F3-T9).
///
/// مرآة `src/features/enrol/api.ts` حرفيًا: القراءة (null إن لم
/// يوجد) + التوليد (upsert على `teacher_id` — الرابط القديم
/// يتوقف فورًا) + التفعيل/الإيقاف. الرابط الكامل يُرجَع مرة
/// واحدة فقط عند التوليد؛ القراءة لا تعيده أبدًا (القاعدة
/// تخزن بصمة التوكن فقط).
abstract interface class EnrolRepository {
  Future<EnrolmentLink?> myLink(String teacherId);
  Future<GeneratedEnrolmentLink> generateLink(String teacherId);
  Future<void> setEnabled(String teacherId, bool enabled);
}
