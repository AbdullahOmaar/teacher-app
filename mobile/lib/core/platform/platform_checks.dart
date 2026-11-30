// فحوص المنصة (أندرويد/iOS) خلف استيراد شرطي — `dart:io` غير متاح
// على الويب، فالتحقق يعيش هنا بدل `Platform.isAndroid/isIOS` المباشر.
// على الويب يرجع الاثنان false (أي منصة أخرى ⇒ `unknown` حسب عقود
// المستهلكين)؛ على الموبايل القيمتان كما هما حرفيًا.
export 'platform_checks_io.dart'
    if (dart.library.js_interop) 'platform_checks_web.dart';
