import 'package:mister/features/assistant/data/assistant_service.dart';
import 'package:mister/features/assistant/domain/models/assistant_reply.dart';

/// تنفيذ وهمي لـ AssistantService — لوضع تطوير الواجهة فقط.
///
/// المساعد **مطفأ حاليًا** بقرار مالك (عقود v2.0 §8-3): الواجهة لا
/// تستدعي `send` إطلاقًا؛ وإن استُدعي بالخطأ يُرفض صراحةً بدل
/// محاكاة إجابة — لا إجابات مخترعة من المساعد أبدًا.
class FakeAssistantService implements AssistantService {
  @override
  Future<AssistantReply> send(String teacherId, String message) {
    throw UnsupportedError(
      'المساعد مطفأ حاليًا — التفعيل قرار مالك (عقود v2.0 §8-3)',
    );
  }
}
