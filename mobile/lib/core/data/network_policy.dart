import 'dart:async';

/// سياسة المهلات الزمنية الموحّدة لنداءات الشبكة — إصلاح OFF-02.
///
/// قبل هذه السياسة لم يكن في طبقة الشبكة أي `.timeout()` (الموضع
/// الوحيد: مسابير أدمن المنصة بمهلاتها الخاصة) — فأي اتصال معلّق
/// على شبكة ضعيفة كان يعلّق التحميل/الحفظ للأبد: لا حالة خطأ
/// مصممة ولا زر إعادة محاولة. الآن كل نداء يمر من العميل الوحيد
/// (`SupabaseServiceImpl`) وبوابة المصادقة (`SupabaseAuthGateway`)
/// محكوم بمهلة من هنا، وانقضاؤها يرمي [TimeoutException] يحوّلها
/// `mapSupabaseError` إلى `AppError.timeout()` (مفتاح
/// `common_timeout`) — الرسالة المصممة القائمة.
///
/// القيم مضبوطة لشبكات موبايل مصرية ضعيفة/متقطعة (3G فعلي وازدحام
/// مسائي): أطول من مهلات الويب المعتادة حتى لا نقطع طلبات بطيئة
/// لكنها حية، وأقصر من صبر المستخدم أمام شاشة تحميل صامتة.
abstract final class NetworkPolicy {
  /// قراءات PostgREST وRPC وعدّ وروابط موقّعة: طلبات خفيفة عادةً،
  /// و15 ثانية سقف سخي حتى على اتصال بطيء قبل إعلان الفشل.
  static const Duration read = Duration(seconds: 15);

  /// كتابات (إدخال/تحديث/حذف/upsert) ونداءات المصادقة: الكتابة
  /// أثقل خادميًا (قيود/مشغلات) فتأخذ هامشًا أكبر — 20 ثانية.
  static const Duration write = Duration(seconds: 20);

  /// استثناء موثّق — رفع البايتات (إثباتات دفع/شعار): حجم الملف
  /// على uplink ضعيف يجعل مهلة الكتابة قاطعة لرفع حي، فالسقف
  /// 60 ثانية. ليست «بلا مهلة» — رفع معلّق فعليًا يفشل بعدها.
  static const Duration upload = Duration(seconds: 60);

  /// استثناء موثّق — دوال Edge (المساعد الذكي/استخراج الإثباتات):
  /// توليد LLM أو معالجة ملف على الخادم يتجاوز مشروعيًا مهلة
  /// الكتابة، فالسقف 60 ثانية كما في الرفع.
  static const Duration function = Duration(seconds: 60);
}

/// تطبيق مهلة السياسة على نداء شبكة واحد: انقضاء المهلة يرمي
/// [TimeoutException] (من `Future.timeout`) فيلتقطه محوّل الأخطاء
/// المركزي ويعرضه بالرسالة المصممة — لا نص خام يصل للواجهة.
extension NetworkTimeout<T> on Future<T> {
  /// الآلية الواحدة: كل المهلات المسماة تمر من هنا.
  Future<T> withTimeoutPolicy(Duration duration) => timeout(duration);

  /// مهلة القراءة ([NetworkPolicy.read]).
  Future<T> withReadTimeout() => withTimeoutPolicy(NetworkPolicy.read);

  /// مهلة الكتابة ([NetworkPolicy.write]).
  Future<T> withWriteTimeout() => withTimeoutPolicy(NetworkPolicy.write);

  /// مهلة الرفع ([NetworkPolicy.upload]) — للبايتات فقط.
  Future<T> withUploadTimeout() => withTimeoutPolicy(NetworkPolicy.upload);

  /// مهلة دوال Edge ([NetworkPolicy.function]).
  Future<T> withFunctionTimeout() => withTimeoutPolicy(NetworkPolicy.function);
}
