import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:mister/features/push/data/push_messaging_gateway.dart';

/// تنفيذ FCM الحقيقي (F3-T13 — عقود v3.10 §9-11-أ) خلف واجهة
/// [PushMessagingGateway] نفسها — لا يُربط في `pushMessagingGatewayProvider`
/// إلا عند التفعيل، والافتراضي حتى ذلك الحين هو [DormantPushGateway].
///
/// خطوة التفعيل (بوابة مالك — مشروع Firebase):
/// ١) ملفا التسجيل: `google-services.json` (أندرويد) ولاحقًا
///    `GoogleService-Info.plist` + مفتاح APNs (iOS).
/// ٢) إضافة Gradle ‏`com.google.gms.google-services` في android/app —
///    لا تُطبَّق قبل وجود الملف (غيابه يكسر بناء الـAPK).
/// ٣) `Firebase.initializeApp()` عند الإقلاع قبل أي استخدام للبوابة
///    (الوصول إلى [FirebaseMessaging.instance] بلا تهيئة يرمي).
/// ٤) ربط هذه البوابة في `pushMessagingGatewayProvider` وقلب
///    `FeatureFlags.pushNotifications` + ضبط سرّ `FCM_SERVICE_ACCOUNT`
///    على الخادم (بدونه ترد دالة send-fcm ‏503 ‏`push_not_configured`).
class FirebasePushGateway implements PushMessagingGateway {
  FirebasePushGateway([FirebaseMessaging? messaging])
      : _messaging = messaging ?? FirebaseMessaging.instance;

  final FirebaseMessaging _messaging;

  @override
  Future<String?> currentToken() => _messaging.getToken();

  @override
  Stream<String> get tokenRefreshes => _messaging.onTokenRefresh;

  @override
  Future<bool> requestPermission() async {
    final settings = await _messaging.requestPermission();
    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }
}
