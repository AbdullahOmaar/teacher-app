import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:mister/core/platform/platform_checks.dart';
import 'package:mister/features/auth/data/app_lock_service.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';

/// بوابة معلومات الجهاز — تُعزل `device_info_plus` لتُختبَر بوهمي
/// (نمط `BiometricGateway` في `app_lock_service.dart`).

/// معلومات الجهاز الدنيا التي تحتاجها بصمة الأدمن.
typedef DeviceInfoData = ({String model, String osVersion, DeviceOs os});

abstract class DeviceInfoGateway {
  Future<DeviceInfoData> info();
}

/// تنفيذ `device_info_plus` — أندرويد/iOS؛ أي منصة أخرى ⇒
/// `unknown` (لا بصمة مخترعة — التنفيذ يرجع null عند غياب البيانات).
class DeviceInfoPlusGateway implements DeviceInfoGateway {
  DeviceInfoPlusGateway([DeviceInfoPlugin? plugin])
      : _plugin = plugin ?? DeviceInfoPlugin();

  final DeviceInfoPlugin _plugin;

  @override
  Future<DeviceInfoData> info() async {
    if (isAndroid) {
      final android = await _plugin.androidInfo;
      return (
        model: android.model,
        osVersion: android.version.release,
        os: DeviceOs.android,
      );
    }
    if (isIOS) {
      final ios = await _plugin.iosInfo;
      return (
        model: ios.model,
        osVersion: ios.systemVersion,
        os: DeviceOs.ios,
      );
    }
    return (model: 'unknown', osVersion: '', os: DeviceOs.unknown);
  }
}

/// مفتاح معرّف التثبيت في التخزين الآمن.
const String installIdKey = 'mister.device.install_id';

/// معرّف التثبيت المستقر: يُقرأ من التخزين الآمن، ويُولَّد (128 بت
/// عشوائية بصيغة hex) ويُحفظ عند أول استخدام. لا يُرسل خامًا أبدًا —
/// الهاش وحده يُرسل ويُخزَّن.
Future<String> readOrCreateInstallId(SecureKeyValueStore store) async {
  final existing = await store.read(installIdKey);
  if (existing != null && existing.isNotEmpty) return existing;
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  final id = bytes
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
  await store.write(installIdKey, id);
  return id;
}

/// سلسلة إدخال البصمة — حرفيًا: `model|osVersion|installId`
/// (الطراز + إصدار النظام + معرّف التثبيت، مفصولة بـ `|`).
/// بلا IP إطلاقًا وبلا سلسلة وكيل خام.
String deviceFingerprintInput({
  required String model,
  required String osVersion,
  required String installId,
}) =>
    '$model|$osVersion|$installId';

/// بصمة SHA-256 (hex) لسلسلة الإدخال.
String deviceFingerprintHash(String input) =>
    sha256.convert(utf8.encode(input)).toString();

/// التسمية المخزنة للجهاز على الموبايل — `"$model / $os"` برمزين:
/// الطراز خام (يعرضه `deviceLabelText` كما هو — ليس متصفحًا معروفًا)
/// والنظام يُترجم (`android` ⇒ «أندرويد» …).
String mobileDeviceLabel({required String model, required DeviceOs os}) =>
    '$model / ${os.wire}';
