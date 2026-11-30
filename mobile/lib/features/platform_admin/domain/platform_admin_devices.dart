import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_support_models.dart';

/// هوية الجهاز النقية — عقود §9-4 v3.9.
/// مرآة `platform-admin/devices.ts` حرفيًا (بصمة وكيل المستخدم).
///
/// على الموبايل بلا وكيل مستخدم: `currentDeviceIdentity()` في
/// التنفيذ تبني السلسلة المُطَبَّعة من طراز الجهاز + إصدار النظام +
/// معرّف التثبيت (انظر `device_info_gateway.dart` — سلسلة الإدخال
/// موثّقة حرفيًا هناك)، ثم تُحسب بصمتها SHA-256.

/// مدخل بصمة الجهاز — وكيل المستخدم + بياناته المنظمة إن توفرت.
class DeviceIdentityInput {
  const DeviceIdentityInput({
    required this.userAgent,
    this.brands,
    this.platform,
  });

  final String userAgent;
  final List<({String brand, String version})>? brands;
  final String? platform;
}

/// هوية الجهاز النقية: البصمة المُطَبَّعة + المتصفح + النظام.
class DeviceIdentity {
  const DeviceIdentity({
    required this.normalized,
    required this.browser,
    required this.os,
  });

  /// السلسلة المُطَبَّعة التي تُحسب بصمتها (بلا أرقام إصدارات).
  final String normalized;
  final DeviceBrowser browser;
  final DeviceOs os;
}

/// علامة «ليست علامة تجارية» في userAgentData.brands — دهون خصوصية تُستبعد.
bool _isNotBrand(String brand) =>
    brand.trim().toLowerCase().startsWith('not');

/// تطبيع وكيل المستخدم إلى سلسلة مستقرة عبر تحديثات المتصفح الروتينية:
/// • ببيانات منظمة (userAgentData.brands): أسماء العلامات فقط (بلا
///   إصدارات)، مرتبة ومفصولة بـ '|' — تحديث كروم 120 ← 121 لا يغيّرها.
/// • بلا بيانات منظمة: تقسيم السلسلة الخام إلى رموز وحذف أي رمز يحمل
///   رقماً (أرقام إصدارات وبنايات مثل 15E148 و17_2 تسقط كلها)، مع
///   إزالة التكرار مع حفظ الترتيب — تحديث iOS أو رقم بناء لا يغيّرها.
/// سلسلة فارغة تسقط إلى 'unknown' حتى تبقى البصمة محسوبة دائماً.
String normalizeUserAgent(
  String userAgent, [
  List<({String brand, String version})>? brands,
]) {
  if (brands != null && brands.isNotEmpty) {
    final names = <String>{
      for (final b in brands)
        if (b.brand.trim().toLowerCase().isNotEmpty &&
            !_isNotBrand(b.brand))
          b.brand.trim().toLowerCase(),
    }.toList()
      ..sort();
    if (names.isNotEmpty) return names.join('|');
  }
  final tokens = userAgent
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((tok) => tok.isNotEmpty && !RegExp(r'\d').hasMatch(tok));
  final deduped = <String>{...tokens};
  return deduped.isNotEmpty ? deduped.join(' ') : 'unknown';
}

DeviceBrowser _detectBrowser(String normalized) {
  final s = normalized.toLowerCase();
  if (s.contains('edg') || s.contains('edge')) return DeviceBrowser.edge;
  if (s.contains('firefox')) return DeviceBrowser.firefox;
  if (s.contains('chrome')) return DeviceBrowser.chrome;
  if (s.contains('safari')) return DeviceBrowser.safari;
  if (s.contains('chromium')) return DeviceBrowser.chromium;
  return DeviceBrowser.unknown;
}

DeviceOs? _detectOsFromPlatform(String? platform) {
  final p = (platform ?? '').trim().toLowerCase();
  if (p.isEmpty) return null;
  if (p.contains('windows')) return DeviceOs.windows;
  if (p.contains('mac')) return DeviceOs.macos;
  if (p.contains('ios') || p.contains('iphone') || p.contains('ipad')) {
    return DeviceOs.ios;
  }
  if (p.contains('android')) return DeviceOs.android;
  if (p.contains('chrome os') || p == 'chromeos') return DeviceOs.chromeos;
  if (p.contains('linux')) return DeviceOs.linux;
  return null;
}

DeviceOs _detectOsFromTokens(String normalized) {
  final s = normalized.toLowerCase();
  if (s.contains('iphone') || s.contains('ipad')) return DeviceOs.ios;
  if (s.contains('android')) return DeviceOs.android;
  if (s.contains('windows')) return DeviceOs.windows;
  if (s.contains('cros')) return DeviceOs.chromeos;
  if (s.contains('mac')) return DeviceOs.macos;
  if (s.contains('linux')) return DeviceOs.linux;
  return DeviceOs.unknown;
}

/// هوية الجهاز النقية من وكيل المستخدم: البصمة المُطَبَّعة + المتصفح
/// + النظام. النظام من userAgentData.platform عند توفره (أدق —
/// العلامات لا تحمل نظاماً)، وإلا من رموز السلسلة الخام.
DeviceIdentity buildDeviceIdentity(DeviceIdentityInput input) {
  final normalized = normalizeUserAgent(input.userAgent, input.brands);
  final browser = _detectBrowser(normalized);
  final os =
      _detectOsFromPlatform(input.platform) ?? _detectOsFromTokens(normalized);
  return DeviceIdentity(normalized: normalized, browser: browser, os: os);
}

/// التسمية المخزنة للجهاز — رمزان إنجليزيان ثابتان (العرض يترجمهما).
String deviceLabelFor(DeviceIdentity identity) =>
    '${identity.browser.wire} / ${identity.os.wire}';

/// هل يوجد جهاز غير موثوق في القائمة؟ (قرار الشريط — نقي).
bool hasUntrustedDevice(List<AdminDevice>? devices) =>
    (devices ?? []).any((d) => !d.trusted);
