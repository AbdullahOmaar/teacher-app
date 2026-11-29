import 'package:mister/features/notifications/domain/models/alert.dart';

/// عقود فيز 2 v2.0 (§8-3) — واجهة NotificationsRepository
/// (notifications/api.ts — ‏`fetchAlerts`).
///
/// ملاحظة عقد: `fetchAlerts` في الويب تأخذ (teacherId, today, isOwner)
/// — والتنبيهات المالية (fin/proof/backup) تُشتق للمالك فقط؛
/// والعقد هنا يأخذ `teacherId` وحده، فلا مصدر دور في الموبايل
/// يتيح إعادة إنتاج بوابة المالك — فجوة مُبلَّغة باسمها.
abstract class NotificationsRepository {
  Future<List<AlertItem>> alerts(String teacherId);
}
