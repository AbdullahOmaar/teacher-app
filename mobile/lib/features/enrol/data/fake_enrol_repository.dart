import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/enrol/data/enrol_repository.dart';
import 'package:mister/features/enrol/domain/enrol_models.dart';

/// وهمية حتمية لرابط التسجيل — بذرة ثابتة (تواريخ 2026-11-28
/// 18:30) للاختبارات واللقطات؛ `errorToThrow` يحاكي فشل
/// القراءة/التوليد/الحفظ. التوليد يعيد رابطًا ثابتًا حتميًا
/// (التوكن الخام عشوائي في التنفيذ الحقيقي فقط).
class FakeEnrolRepository implements EnrolRepository {
  FakeEnrolRepository({EnrolmentLink? link}) : link = link ?? _seed;

  static final _seed = EnrolmentLink(
    teacherId: 'fake-teacher',
    // رمز محفوظ (ما بعد 0111) — الرابط ظاهر دائمًا (D3)؛ حالة
    // ما قبل 0111 تُضبط في الاختبارات بـtokenPlain: null.
    tokenPlain: 'fake-token',
    enabled: true,
    lastUsedAt: DateTime.utc(2026, 11, 28, 16, 30),
    createdAt: DateTime.utc(2026, 11, 28, 12, 30),
    updatedAt: DateTime.utc(2026, 11, 28, 16, 30),
  );

  /// الرابط الحالي (null = لا يوجد رابط بعد) — قابل للضبط في
  /// الاختبارات واللقطات (null = حالة «لا يوجد رابط»).
  EnrolmentLink? link;

  /// الخطأ الذي تُرميه العمليات (null = النجاح).
  AppError? errorToThrow;

  /// عدد مرات استدعاء التوليد — للفحص في الاختبارات.
  int generateCalls = 0;

  @override
  Future<EnrolmentLink?> myLink(String teacherId) async {
    if (errorToThrow != null) throw errorToThrow!;
    if (link == null || link!.teacherId != teacherId) return null;
    return link;
  }

  @override
  Future<GeneratedEnrolmentLink> generateLink(String teacherId) async {
    if (errorToThrow != null) throw errorToThrow!;
    generateCalls++;
    const link = 'https://teacher-app-prod.pages.dev/book?t=fake-token';
    this.link = EnrolmentLink(
      teacherId: teacherId,
      tokenPlain: 'fake-token',
      enabled: true,
      lastUsedAt: null,
      createdAt: DateTime.utc(2026, 11, 28, 18, 30),
      updatedAt: DateTime.utc(2026, 11, 28, 18, 30),
    );
    return const GeneratedEnrolmentLink(
      link: link,
      centreLink: 'https://teacher-app-prod.pages.dev/centre?t=fake-token',
    );
  }

  @override
  Future<void> setEnabled(String teacherId, bool enabled) async {
    if (errorToThrow != null) throw errorToThrow!;
    if (link == null) {
      throw const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'enrol_card_toggle_error',
      );
    }
    link = EnrolmentLink(
      teacherId: link!.teacherId,
      tokenPlain: link!.tokenPlain,
      enabled: enabled,
      lastUsedAt: link!.lastUsedAt,
      createdAt: link!.createdAt,
      updatedAt: DateTime.utc(2026, 11, 28, 18, 30),
    );
  }
}
