import 'package:mister/features/profile/data/profile_models.dart';

/// تحققات خالصة للملف العام — عقود v3.3 §9-3 (F3-T4 — خط أ).
/// مرآة حرفية لدوال الويب: `src/features/profile/api.ts`
/// (isValidProfileSlug / normalizeProfileSlug / validateContentInput /
/// isValidExternalUrl / isValidCoverUrl / buildPublicProfileUrl /
/// isProfileSchemaMissing)، و`src/lib/handle.ts` (كل دوال الاسم)،
/// و`src/lib/imageUrl.ts` (isSafeImageUrl / safeImageUrl)،
/// و`src/features/profile/nextSession.ts` (nextSessionFromDays).
/// كل خطأ يرجع مفتاح ARB (لا نص مترجم) — الواجهة تعرض ترجمته فقط.

// ---------------------------------------------------------------------------
// السلاج القديم (0074)
// ---------------------------------------------------------------------------

/// قاعدة السلاج — مرآة قيد المخطط حرفيًا.
final RegExp profileSlugRe = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');

bool isValidProfileSlug(String slug) =>
    slug.length >= 3 && slug.length <= 40 && profileSlugRe.hasMatch(slug);

/// تطبيع إدخال السلاج: صغير + مسافات لشرطات + نزع أي حرف غير مسموح.
String normalizeProfileSlug(String raw) => raw
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'[\s_]+'), '-')
    .replaceAll(RegExp(r'[^a-z0-9-]'), '')
    .replaceAll(RegExp(r'-+'), '-')
    .replaceAll(RegExp(r'^-+|-+$'), '');

// ---------------------------------------------------------------------------
// اسم المستخدم العام — Handle (0085)
// ---------------------------------------------------------------------------

const int handleMinLength = 3;
const int handleMaxLength = 30;

/// صيغة الاسم — مرآة قيد teachers_handle_format في 0085.
final RegExp handleRe = RegExp(r'^[a-z0-9][a-z0-9._]*[a-z0-9]$');

/// الكلمات المحجوزة — مرآة بذرة reserved_handles في 0085 حرفيًا (88).
/// أي تعديل هنا لازم يقابله تعديل في البذرة (والعكس).
const Set<String> reservedHandles = {
  'admin',
  'administrator',
  'superadmin',
  'sysadmin',
  'mister',
  'mr',
  'misterapp',
  'misteracademy',
  'support',
  'help',
  'helpdesk',
  'customerservice',
  'root',
  'system',
  'official',
  'team',
  'staff',
  'moderator',
  'mod',
  'manager',
  'owner',
  '3a',
  '3aautomation',
  'automation',
  'platform',
  'company',
  'teacher',
  'teachers',
  'student',
  'students',
  'school',
  'center',
  'centre',
  'academy',
  'login',
  'signup',
  'register',
  'account',
  'settings',
  'profile',
  'home',
  'dashboard',
  'api',
  'app',
  'web',
  'mail',
  'email',
  'contact',
  'about',
  'terms',
  'privacy',
  'security',
  'billing',
  'payment',
  'payments',
  'pricing',
  'blog',
  'news',
  'store',
  'shop',
  'booking',
  'book',
  'portal',
  'guardian',
  'parent',
  'demo',
  'test',
  'testing',
  'null',
  'undefined',
  'anonymous',
  'info',
  'sales',
  'marketing',
  'jobs',
  'careers',
  'press',
  'legal',
  'abuse',
  'postmaster',
  'webmaster',
  'noreply',
  'no-reply',
  'notifications',
  'alerts',
  'updates',
  'service',
  'services',
};

/// تطبيع إدخال الاسم عند حدّ الادعاء/الإرسال: قصّ + صغير.
/// عقد إدخال الحقول (MR-D42): الحقل يُبقي القيمة كما كتبها المستخدم
/// حرفيًا ولا ينزع أي حرف صامتًا أبدًا — أي حرف خارج الصيغة يبقى
/// ظاهرًا ويُرفَض بـ isValidHandle مع رسالة عربية.
String normalizeHandleInput(String raw) => raw.trim().toLowerCase();

/// هل الاسم صالح الصيغة؟ (مرآة فحص الدالتين الخادميتين)
bool isValidHandle(String handle) =>
    handle.length >= handleMinLength &&
    handle.length <= handleMaxLength &&
    handleRe.hasMatch(handle) &&
    !handle.contains('..');

/// هل الاسم كلمة محجوزة؟
bool isReservedHandle(String handle) => reservedHandles.contains(handle);

/// تزليق نص حرّ لقاعدة اسم — مرآة handle_slugify في 0085:
/// صغير → كل تتابع غير [a-z0-9._] يصير شرطة سفلية → ضغط تكرارات
/// النقاط والشرطات → قصّ الأطراف → سقف 30 حرفاً بقصّ طرفي نظيف.
String slugifyHandleBase(String text) {
  var v = text.toLowerCase();
  v = v.replaceAll(RegExp(r'[^a-z0-9._]+'), '_');
  v = v.replaceAll(RegExp(r'\.{2,}'), '.');
  v = v.replaceAll(RegExp(r'_{2,}'), '_');
  v = v.replaceAll(RegExp(r'^[._]+'), '');
  v = v.replaceAll(RegExp(r'[._]+$'), '');
  if (v.length > handleMaxLength) {
    v = v.substring(0, handleMaxLength).replaceAll(RegExp(r'[._]+$'), '');
  }
  return v;
}

/// الجزء المحلي من بريد (قبل @) — مصدر الاقتراح الأول.
String emailLocalPart(String email) => email.split('@')[0];

/// اقتراحات أسماء من الاسم المعروض والبريد — مرآة أولوية التعبئة
/// الخلفية في 0085 (البريد ثم الاسم) مع لواحق رقمية عند التصادم.
/// الناتج: مرشّحون صالحون غير محجوزين، بلا تكرار، بحد أقصى 4 —
/// الإتاحة الفعلية يفحصها الخادم لكل مرشّح عند العرض.
List<String> suggestHandles(String name, String email) {
  final bases = <String>[];
  for (final raw in [emailLocalPart(email), name]) {
    final base = slugifyHandleBase(raw);
    if (base.length >= handleMinLength && !bases.contains(base)) {
      bases.add(base);
    }
  }
  if (bases.isEmpty) bases.add('teacher');

  final out = <String>[];
  void push(String candidate) {
    if (out.length < 4 &&
        isValidHandle(candidate) &&
        !isReservedHandle(candidate) &&
        !out.contains(candidate)) {
      out.add(candidate);
    }
  }

  for (final base in bases) {
    push(base);
    for (final n in [2, 3]) {
      final suffix = n.toString();
      // slice في JS يقصّ بصمت؛ substring في Dart يرمي عند تجاوز
      // الطول — فالقصّ هنا مشروط بطول القاعدة.
      final truncated = base.length > handleMaxLength - suffix.length
          ? base.substring(0, handleMaxLength - suffix.length)
          : base;
      push(truncated + suffix);
    }
  }
  return out;
}

/// هل سبب الإتاحة يعني «تقدر تاخده»؟ (جديد، أو اسمك الحالي/القديم)
bool isAvailableReason(HandleAvailabilityReason reason) =>
    reason == HandleAvailabilityReason.ok ||
    reason == HandleAvailabilityReason.ownCurrent ||
    reason == HandleAvailabilityReason.ownReleased;

/// محلّل صارم لحمولة handle_availability — أي تشوّه يرجع null.
HandleAvailability? parseHandleAvailability(Object? data) {
  if (data is! Map) return null;
  final available = data['available'];
  if (available is! bool) return null;
  final reasonRaw = data['reason'];
  if (reasonRaw is! String) return null;
  final reason = HandleAvailabilityReason.fromWire(reasonRaw);
  if (reason == null) return null;
  final handle = data['handle'];
  if (handle is! String) return null;
  return HandleAvailability(
    available: available,
    reason: reason,
    handle: handle,
  );
}

// ---------------------------------------------------------------------------
// الروابط (MR-D52 — قاعدة واحدة لكل رابط يكتبه المدرّس)
// ---------------------------------------------------------------------------

const int _maxImageUrlLength = 1000;
final RegExp _whitespaceRe = RegExp(r'\s');
final RegExp _httpSchemeRe = RegExp(r'^https?://', caseSensitive: false);

/// رابط صورة خارجي آمن: http/https فقط، بصيغة URL حقيقية، بلا فراغات.
/// مرآة isSafeImageUrl في `src/lib/imageUrl.ts` حرفيًا.
bool isSafeImageUrl(Object? raw) {
  if (raw is! String) return false;
  final v = raw.trim();
  if (v.isEmpty || v.length > _maxImageUrlLength || _whitespaceRe.hasMatch(v)) {
    return false;
  }
  if (!_httpSchemeRe.hasMatch(v)) return false;
  final uri = Uri.tryParse(v);
  if (uri == null) return false;
  return (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.contains('.');
}

/// رابط الصورة الآمن نفسه بعد التقليم، أو null عندما يكون غير آمن/غائباً.
String? safeImageUrl(String? raw) {
  if (raw == null) return null;
  final v = raw.trim();
  return isSafeImageUrl(v) ? v : null;
}

/// رابط خارجي صالح — يفوّض لقاعدة روابط الصور المشتركة.
bool isValidExternalUrl(String raw) => isSafeImageUrl(raw);

/// رابط غلاف صالح — نفس قاعدة الروابط الخارجية بسقف 500 (قيد المخطط).
bool isValidCoverUrl(String raw) =>
    raw.trim().length <= 500 && isValidExternalUrl(raw);

// ---------------------------------------------------------------------------
// تحقق إدخال المحتوى/المنشورات — يرجع مفتاح ARB أو null
// ---------------------------------------------------------------------------

/// تحقق إدخال عنصر محتوى — مرآة قيد المخطط: المقال يحتاج نصاً،
/// وغيره يحتاج رابطاً خارجياً صالحاً. يرجع مفتاح خطأ ARB أو null.
String? validateContentInput(ContentInput input) {
  if (input.title.trim().isEmpty || input.title.length > 160) {
    return 'profile_err_title_required';
  }
  if (input.kind == ProfileContentKind.article) {
    if (input.body == null || input.body!.trim().isEmpty) {
      return 'profile_err_body_required';
    }
  } else {
    if (input.externalUrl == null || !isValidExternalUrl(input.externalUrl!)) {
      return 'profile_err_url_invalid';
    }
  }
  return null;
}

/// تحقق إدخال منشور — مرآة save() في ProfilePostsPage: العنوان
/// والنص مطلوبان. يرجع مفتاح خطأ ARB أو null.
String? validatePostInput(PostInput input) {
  if (input.title.trim().isEmpty) return 'profile_err_title_required';
  if (input.body.trim().isEmpty) return 'profile_err_body_required';
  return null;
}

// ---------------------------------------------------------------------------
// كاشف غياب المخطط + رابط عام + الحصة الجاية
// ---------------------------------------------------------------------------

bool _isMissingRpcFunction({String? code, String? message}) {
  if (code == null && message == null) return false;
  return code == '42883' ||
      code == 'PGRST202' ||
      (message ?? '').contains('does not exist');
}

/// غياب مخطط 0074/0085 (جدول/دالة غير مطبّقة بعد) — مرآة
/// isProfileSchemaMissing في الويب حرفيًا. الدالة الخالصة تأخذ
/// الكود والرسالة (AppError لا يحملهما)؛ والإشارة وقت التشغيل تصل
/// عبر `common_schema_missing` من التعيين في AppError.fromPostgresCode.
bool isProfileSchemaMissing({String? code, String? message}) {
  if (_isMissingRpcFunction(code: code, message: message)) return true;
  if (code == 'PGRST205' || code == '42P01') return true;
  final msg = message ?? '';
  return msg.contains('teacher_profile') &&
      (msg.contains('does not exist') || msg.contains('schema cache'));
}

/// رابط الصفحة العامة الكامل لسلاج معطى.
String buildPublicProfileUrl(String origin, String slug) =>
    '$origin/t/${Uri.encodeComponent(slug)}';

/// الحصة الجاية من أيام أسبوع متكررة + وقت بداية — حساب محلي خالص.
/// الأيام بأرقام getDay() (0=الأحد) كمرآة قاعدة توليد الحصص.
({String date, String time})? nextSessionFromDays(
  List<int> days,
  String startTime, [
  DateTime? now,
]) {
  if (days.isEmpty) return null;
  final current = now ?? DateTime.now();
  final time = startTime.length >= 5 ? startTime.substring(0, 5) : startTime;
  final parts = time.split(':');
  if (parts.length != 2) return null;
  final hh = int.tryParse(parts[0]);
  final mm = int.tryParse(parts[1]);
  if (hh == null || mm == null) return null;
  for (var add = 0; add <= 7; add++) {
    final d = DateTime(current.year, current.month, current.day + add);
    // weekday في Dart: الاثنين=1..الأحد=7؛ getDay في JS: الأحد=0.
    final jsDay = d.weekday % 7;
    if (!days.contains(jsDay)) continue;
    // حصة اليوم التي فات وقتها لا تُعرض «جاية» — التكرار التالي بعد أسبوع.
    if (add == 0 && current.hour * 60 + current.minute >= hh * 60 + mm) {
      continue;
    }
    final yyyy = d.year.toString();
    final mo = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return (date: '$yyyy-$mo-$dd', time: time);
  }
  return null;
}

// ---------------------------------------------------------------------------
// يوتيوب + الدروس + الملفات + الحمولة العامة (مزامنة 2026-12-10)
// مرآة youtube.ts / lessons.ts / api.ts في الويب حرفيًا.
// ---------------------------------------------------------------------------

/// مرجع يوتيوب مفهوم: فيديو أو قائمة تشغيل.
sealed class YouTubeRef {
  const YouTubeRef();
}

class YouTubeVideoRef extends YouTubeRef {
  const YouTubeVideoRef(this.videoId);
  final String videoId;
}

class YouTubePlaylistRef extends YouTubeRef {
  const YouTubePlaylistRef(this.playlistId);
  final String playlistId;
}

final RegExp _videoIdRe = RegExp(r'^[A-Za-z0-9_-]{11}$');
final RegExp _playlistIdRe = RegExp(r'^[A-Za-z0-9_-]{10,}$');
const Set<String> _youtubeHosts = {
  'youtube.com',
  'www.youtube.com',
  'm.youtube.com',
  'music.youtube.com',
  'www.youtube-nocookie.com',
  'youtube-nocookie.com',
};

/// فهم رابط يوتيوب — مرآة parseYouTubeUrl في الويب حرفيًا.
YouTubeRef? parseYouTubeUrl(String? raw) {
  if (raw == null) return null;
  final uri = Uri.tryParse(raw.trim());
  if (uri == null) return null;
  if (uri.scheme != 'http' && uri.scheme != 'https') return null;
  final host = uri.host.toLowerCase();
  final seg = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (host == 'youtu.be') {
    final id = seg.isEmpty ? '' : seg[0];
    return _videoIdRe.hasMatch(id) ? YouTubeVideoRef(id) : null;
  }
  if (!_youtubeHosts.contains(host)) return null;
  if (seg.isEmpty) return null;
  switch (seg[0]) {
    case 'watch':
      final v = uri.queryParameters['v'] ?? '';
      if (_videoIdRe.hasMatch(v)) return YouTubeVideoRef(v);
      final list = uri.queryParameters['list'] ?? '';
      if (_playlistIdRe.hasMatch(list)) return YouTubePlaylistRef(list);
      return null;
    case 'playlist':
      final list = uri.queryParameters['list'] ?? '';
      return _playlistIdRe.hasMatch(list) ? YouTubePlaylistRef(list) : null;
    case 'embed':
      if (seg.length > 1 && seg[1] == 'videoseries') {
        final list = uri.queryParameters['list'] ?? '';
        return _playlistIdRe.hasMatch(list) ? YouTubePlaylistRef(list) : null;
      }
      final id = seg.length > 1 ? seg[1] : '';
      return _videoIdRe.hasMatch(id) ? YouTubeVideoRef(id) : null;
    case 'shorts':
    case 'live':
      final id = seg.length > 1 ? seg[1] : '';
      return _videoIdRe.hasMatch(id) ? YouTubeVideoRef(id) : null;
    default:
      return null;
  }
}

/// الصورة المصغّرة الرسمية للفيديو (القوائم بلا مصغّرة رسمية).
String? youTubeThumbnailUrl(YouTubeRef ref) => switch (ref) {
      YouTubeVideoRef(:final videoId) =>
        'https://i.ytimg.com/vi/$videoId/hqdefault.jpg',
      YouTubePlaylistRef() => null,
    };

/// تحقق إدخال درس (0113) — مرآة validateLessonInput في الويب:
/// العنوان أولًا، ثم «القائمة فيديوهات بس»، ثم شكل كل نوع.
String? validateLessonInput(LessonInput input, ProfileContentKind parentKind) {
  if (input.title.trim().isEmpty || input.title.length > 160) {
    return 'profile_err_title_required';
  }
  if (parentKind == ProfileContentKind.playlist &&
      input.kind != ProfileLessonKind.video) {
    return 'profile_err_lesson_kind_for_playlist';
  }
  switch (input.kind) {
    case ProfileLessonKind.video:
      final ref = parseYouTubeUrl(input.externalUrl);
      if (ref is! YouTubeVideoRef) {
        return 'profile_err_lesson_video_invalid';
      }
    case ProfileLessonKind.pdf:
      if (input.externalUrl == null ||
          !isValidExternalUrl(input.externalUrl!)) {
        return 'profile_err_url_invalid';
      }
    case ProfileLessonKind.article:
      if (input.body == null || input.body!.trim().isEmpty) {
        return 'profile_err_body_required';
      }
  }
  return null;
}

/// تحويل الأرقام العربية المشرقية لمقابلاتها اللاتينية.
String _toAsciiDigits(String s) => s.replaceAllMapped(
      RegExp(r'[٠-٩]'),
      (m) => '${m.group(0)!.codeUnitAt(0) - 0x660}',
    );

final RegExp _clockRe = RegExp(r'^(\d{1,3}):([0-5]\d)(?::([0-5]\d))?$');

/// فهم تسمية مدة بصيغة ساعة — مرآة parseDurationLabelSeconds.
int? parseDurationLabelSeconds(String? label) {
  if (label == null) return null;
  final m = _clockRe.firstMatch(_toAsciiDigits(label.trim()));
  if (m == null) return null;
  final first = int.parse(m.group(1)!);
  final second = int.parse(m.group(2)!);
  final third = m.group(3);
  return third == null
      ? first * 60 + second
      : first * 3600 + second * 60 + int.parse(third);
}

/// تنسيق ثوانٍ لتسمية ساعة — مرآة formatDurationSeconds.
String formatDurationSeconds(int totalSeconds) {
  String pad2(int n) => n.toString().padLeft(2, '0');
  final h = totalSeconds ~/ 3600;
  final m = (totalSeconds % 3600) ~/ 60;
  final s = totalSeconds % 60;
  return h > 0 ? '$h:${pad2(m)}:${pad2(s)}' : '$m:${pad2(s)}';
}

/// إجمالي مدة دروس — null لو ولا تسمية قابلة للفهم.
String? totalDurationLabel(Iterable<String?> labels) {
  var total = 0;
  var any = false;
  for (final label in labels) {
    final secs = parseDurationLabelSeconds(label);
    if (secs != null) {
      total += secs;
      any = true;
    }
  }
  return any ? formatDurationSeconds(total) : null;
}

/// bucket محتوى الكتب/الدروس (0105) وحد ملف PDF (20MB).
const String profileContentBucket = 'teacher-content';
const int bookPdfMaxBytes = 20 * 1024 * 1024;

/// تحقق نقي من ملف PDF مختار — مرآة validateBookPdfFile.
String? validateBookPdfFile({
  required String? contentType,
  required int size,
  required String name,
}) {
  final isPdf =
      contentType == 'application/pdf' || name.toLowerCase().endsWith('.pdf');
  if (!isPdf) return 'profile_err_pdf_invalid';
  if (size > bookPdfMaxBytes) return 'profile_err_pdf_too_large';
  return null;
}

/// مسار التخزين من رابط عام خاص بنا — null للروابط الخارجية فلا
/// يُحذف من التخزين شيء ليس لنا أبدًا (مرآة bookFileStoragePath).
String? bookFileStoragePath(String? url) =>
    _storagePathFromPublicUrl(url, profileContentBucket);

/// نفسها لصور الملف في bucket الشعار (مرآة profileImageStoragePath).
String? profileImageStoragePath(String? url) =>
    _storagePathFromPublicUrl(url, 'brand-logos');

String? _storagePathFromPublicUrl(String? url, String bucket) {
  if (url == null) return null;
  final marker = '/storage/v1/object/public/$bucket/';
  final idx = url.indexOf(marker);
  if (idx < 0) return null;
  final path = url.substring(idx + marker.length).split(RegExp(r'[?#]'))[0];
  if (path.isEmpty) return null;
  try {
    return Uri.decodeComponent(path);
  } catch (_) {
    return null;
  }
}

/// هل الرابط ملف PDF؟ — لشارة العرض (مرآة isPdfContentUrl).
bool isPdfContentUrl(String? url) {
  if (url == null) return false;
  if (bookFileStoragePath(url) != null) return true;
  return url.split(RegExp(r'[?#]'))[0].toLowerCase().endsWith('.pdf');
}

/// تحقق نقي من ملف صورة ملف — مرآة validateProfileImageFile
/// (نفس قيود الشعار: JPEG/PNG/WebP + 2MB).
String? validateProfileImageFile({
  required String? contentType,
  required int size,
}) {
  const allowed = {'image/jpeg', 'image/png', 'image/webp'};
  if (!allowed.contains(contentType)) return 'profile_img_format_invalid';
  if (size > 2 * 1024 * 1024) return 'profile_img_too_large';
  return null;
}

final RegExp _accentRe = RegExp(r'^#[0-9a-fA-F]{6}$');

String? _asString(Object? v) => v is String && v.isNotEmpty ? v : null;

Map<String, dynamic>? _asRecord(Object? v) =>
    v is Map ? v.cast<String, dynamic>() : null;

List<PublicProfileLesson> _parsePublicLessons(Object? v) {
  if (v is! List) return const [];
  final out = <PublicProfileLesson>[];
  for (final item in v) {
    final r = _asRecord(item);
    if (r == null) continue;
    final id = _asString(r['id']);
    final title = _asString(r['title']);
    final kind = ProfileLessonKind.values
        .where((k) => k.name == r['lesson_kind'])
        .firstOrNull;
    if (id == null || title == null || kind == null) continue;
    final externalUrl = _asString(r['external_url']);
    final body = _asString(r['body']);
    if (kind == ProfileLessonKind.article
        ? body == null
        : externalUrl == null) {
      continue;
    }
    out.add(
      PublicProfileLesson(
        id: id,
        title: title,
        kind: kind,
        externalUrl: externalUrl,
        body: body,
        durationLabel: _asString(r['duration_label']),
      ),
    );
  }
  return out;
}

/// Shared parser for the public profile and the student portal payloads.
List<PublicProfileLinkItem> parsePublishedCourses(Object? value) =>
    _parseLinkItems(value, withLessons: true);

List<PublicProfileLinkItem> _parseLinkItems(Object? v, {bool withLessons = false}) {
  if (v is! List) return const [];
  final out = <PublicProfileLinkItem>[];
  for (final item in v) {
    final r = _asRecord(item);
    if (r == null) continue;
    final id = _asString(r['id']);
    final title = _asString(r['title']);
    final url = _asString(r['external_url']);
    if (id == null || title == null || url == null) continue;
    out.add(
      PublicProfileLinkItem(
        id: id,
        title: title,
        description: _asString(r['description']),
        externalUrl: url,
        lessons: withLessons ? _parsePublicLessons(r['lessons']) : const [],
      ),
    );
  }
  return out;
}

/// محلّل صارم لحمولة public_teacher_profile — مرآة parsePublicProfile
/// في الويب: الحقول المعلنة فقط، وأي تشوّه جوهري = null (غير موجودة).
/// [publicStorageUrl] يبني رابط الشعار العام من مساره (bucket عام).
PublicProfile? parsePublicProfile(
  Object? data, {
  required String? Function(String bucket, String path) publicStorageUrl,
}) {
  final root = _asRecord(data);
  if (root == null || root['found'] != true) return null;
  final teacher = _asRecord(root['teacher']);
  if (teacher == null) return null;
  final displayName = _asString(teacher['display_name']);
  final slug = _asString(teacher['slug']);
  if (displayName == null || slug == null) return null;

  final brand = _asRecord(root['brand']);
  final posts = <PublicProfilePost>[];
  if (root['posts'] is List) {
    for (final item in root['posts'] as List) {
      final r = _asRecord(item);
      if (r == null) continue;
      final id = _asString(r['id']);
      final title = _asString(r['title']);
      final body = _asString(r['body']);
      if (id == null || title == null || body == null) continue;
      posts.add(
        PublicProfilePost(
          id: id,
          title: title,
          body: body,
          createdAt: _asString(r['created_at']) ?? '',
        ),
      );
    }
  }
  final articles = <PublicProfileArticle>[];
  if (root['articles'] is List) {
    for (final item in root['articles'] as List) {
      final r = _asRecord(item);
      if (r == null) continue;
      final id = _asString(r['id']);
      final title = _asString(r['title']);
      final body = _asString(r['body']);
      if (id == null || title == null || body == null) continue;
      articles.add(
        PublicProfileArticle(
          id: id,
          title: title,
          description: _asString(r['description']),
          body: body,
          createdAt: _asString(r['created_at']) ?? '',
        ),
      );
    }
  }
  final ratings = _asRecord(root['ratings']);
  final ratingItems = <PublicProfileRatingItem>[];
  if (ratings != null && ratings['items'] is List) {
    for (final item in ratings['items'] as List) {
      final r = _asRecord(item);
      if (r == null) continue;
      final id = _asString(r['id']);
      final stars = r['stars'];
      if (id == null || stars is! num) continue;
      ratingItems.add(
        PublicProfileRatingItem(
          id: id,
          stars: stars.toInt(),
          comment: _asString(r['comment']),
          reviewerKind: r['reviewer_kind'] == 'guardian'
              ? ProfileReviewerKind.guardian
              : ProfileReviewerKind.student,
          studentName: _asString(r['student_name']) ?? '',
          createdAt: _asString(r['created_at']) ?? '',
        ),
      );
    }
  }
  final booking = _asRecord(root['booking']);
  final accent = brand == null ? null : _asString(brand['accent']);
  final logoPath = brand == null ? null : _asString(brand['logo_path']);
  final count = ratings?['count'];
  final average = ratings?['average'];
  return PublicProfile(
    displayName: displayName,
    avatarUrl: safeImageUrl(_asString(teacher['avatar_url'])),
    planSlug: _asString(teacher['plan_slug']),
    headline: _asString(teacher['headline']),
    bio: _asString(teacher['bio']),
    coverImageUrl: safeImageUrl(_asString(teacher['cover_image_url'])),
    slug: slug,
    brandName: brand == null ? null : _asString(brand['name']),
    brandLogoUrl:
        logoPath == null ? null : publicStorageUrl('brand-logos', logoPath),
    brandAccent:
        accent != null && _accentRe.hasMatch(accent) ? accent.toLowerCase() : null,
    posts: posts,
    articles: articles,
    books: _parseLinkItems(root['books']),
    courses: parsePublishedCourses(root['courses']),
    playlists: parsePublishedCourses(root['playlists']),
    ratingsCount: count is num ? count.toInt() : 0,
    ratingsAverage: average is num ? average.toDouble() : null,
    ratings: ratingItems,
    bookingAvailable: booking?['available'] == true,
  );
}
/// مرآة `transliterateArabic` في `src/lib/handle.ts`): اسم عربي
/// («أحمد محمد») كان يزلق إلى شرطة سفلية واحدة ثم يُسقط كله،
/// فيخرج التسجيل بلا اسم مستخدم إطلاقًا. الخريطة حرف بحرف + حذف
/// التشكيل والتطويل وتحويل الأرقام العربية-الهندية إلى لاتينية.
const Map<String, String> _arTranslit = {
  '\u0627': 'a', '\u0623': 'a', '\u0625': 'a', '\u0622': 'a',
  '\u0671': 'a', '\u0649': 'a', '\u0629': 'a',
  '\u0628': 'b', '\u062A': 't', '\u062B': 'th', '\u062C': 'j',
  '\u062D': 'h', '\u062E': 'kh', '\u062F': 'd', '\u0630': 'dh',
  '\u0631': 'r', '\u0632': 'z', '\u0633': 's', '\u0634': 'sh',
  '\u0635': 's', '\u0636': 'd', '\u0637': 't', '\u0638': 'z',
  '\u0639': 'a', '\u063A': 'gh', '\u0641': 'f', '\u0642': 'q',
  '\u0643': 'k', '\u0644': 'l', '\u0645': 'm', '\u0646': 'n',
  '\u0647': 'h', '\u0648': 'w', '\u0624': 'w', '\u064A': 'y',
  '\u0626': 'y', '\u0621': '',
};

String transliterateArabic(String text) {
  final out = StringBuffer();
  for (final rune in text.runes) {
    final ch = String.fromCharCode(rune);
    if (ch == '\u0640') continue;
    // التشكيل (فتحة/ضمة/كسرة/شدة/سكون/تنوين…) لا يُنطق حرفاً مستقلاً
    if ((rune >= 0x064B && rune <= 0x065F) || rune == 0x0670) continue;
    out.write(_arTranslit[ch] ?? ch);
  }
  return out
      .toString()
      .replaceAllMapped(
        RegExp(r'[\u0660-\u0669]'),
        (m) => String.fromCharCode(m.group(0)!.codeUnitAt(0) - 0x0660 + 0x30),
      )
      .replaceAllMapped(
        RegExp(r'[\u06F0-\u06F9]'),
        (m) => String.fromCharCode(m.group(0)!.codeUnitAt(0) - 0x06F0 + 0x30),
      );
}

/// مرشّحو اسم مستخدم مضمونون (MR-D121 — مرآة `handleCandidates` في
/// الويب): الاسم المعروض (بعد النقل الصوتي) ثم البريد ثم قاعدة
/// احتياطية؛ كل مرشّح صالح الصيغة وغير محجوز، واللاحقة الرقمية
/// تولّد بدائل عند التصادم — بحد أقصى [limit].
List<String> handleCandidates(String name, [String? email, int limit = 6]) {
  final bases = <String>[];
  void addBase(String raw) {
    final base = slugifyHandleBase(transliterateArabic(raw));
    if (base.length >= handleMinLength && !bases.contains(base)) {
      bases.add(base);
    }
  }

  addBase(name);
  if (email != null) addBase(emailLocalPart(email));
  // احتياطي دائم: 'teacher' نفسه محجوز، و'teacher2' وما بعده صالح
  addBase('teacher');

  final out = <String>[];
  for (final base in bases) {
    for (var n = 1; n <= 4 && out.length < limit; n++) {
      final suffix = n == 1 ? '' : '$n';
      final stem = n == 1
          ? base
          : (base.length > handleMaxLength - suffix.length
                  ? base.substring(0, handleMaxLength - suffix.length)
                  : base)
              .replaceAll(RegExp(r'[._]+$'), '');
      final candidate = stem + suffix;
      if (isValidHandle(candidate) &&
          !isReservedHandle(candidate) &&
          !out.contains(candidate)) {
        out.add(candidate);
      }
    }
  }
  return out;
}
