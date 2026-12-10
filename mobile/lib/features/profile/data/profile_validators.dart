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

/// نقل صوتي مبسّط للحروف العربية ← قاعدة لاتينية صالحة (MR-D121 —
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
