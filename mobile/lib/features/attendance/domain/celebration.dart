/// منطق احتفال إكمال حضور مجموعة — منقول من الويب
/// (`features/attendance/celebration.ts`، خطة الهوية P-7) حرفيًا.
///
/// آلة حالة نقية: شاشة الحضور تُطعمها ملاحظات (حصة، مكتملة؟) فتقرر
/// متى يظهر شريط الاحتفال. القواعد إلزامية من الخطة:
/// ١) عند الانتقال للاكتمال فقط — حصة تُفتح مكتملة أصلًا لا تحتفل
///    (الملاحظة الأولى لها تُسجَّل ولا تُطلق).
/// ٢) مرة واحدة لكل حصة طوال حياة الشاشة — فكّ آخر طالب وإعادة
///    تعليمه لا يعيد الاحتفال، والعودة لحصة احتفلنا بها لا تكرره.
/// ٣) الشريط يختفي عند فكّ الاكتمال أو تبديل الحصة أو إخفاء المستخدم.
/// «غير جاهز» (بيانات الحصة لم تصل بعد) ليس ملاحظة: لا يُسجَّل ولا
/// يُطلق — حتى لا تتسرب حالة «مكتمل عند التحميل» عبر طور التحميل.
class CelebrationTracker {
  const CelebrationTracker({
    this.prevComplete = const {},
    this.celebrated = const {},
    this.visibleSessionId,
  });

  /// آخر اكتمال ملحوظ لكل حصة — أساس كشف الانتقال.
  final Map<String, bool> prevComplete;

  /// حصص احتُفل بها فعلًا — لا تتكرر أبدًا في حياة الشاشة.
  final Set<String> celebrated;

  /// الحصة التي يظهر شريطها الآن، أو null.
  final String? visibleSessionId;

  static const CelebrationTracker initial = CelebrationTracker();

  /// إطعام ملاحظة. [isComplete] = null تعني «لا ملاحظة» (البيانات لم
  /// تجهز): لا تسجيل ولا إطلاق — فقط إخفاء شريط لا يخص الحصة الحالية.
  /// تعيد نفس المرجع عند غياب أي تغيير (استقرار اشتقاقي للشاشة).
  CelebrationTracker observe(String? sessionId, bool? isComplete) {
    if (sessionId == null || isComplete == null) {
      return visibleSessionId != null && visibleSessionId != sessionId
          ? CelebrationTracker(
              prevComplete: prevComplete,
              celebrated: celebrated,
            )
          : this;
    }

    final prev = prevComplete[sessionId];
    var nextCelebrated = celebrated;
    var nextVisible = visibleSessionId;
    if (nextVisible != null && nextVisible != sessionId) {
      nextVisible = null;
    }
    if (isComplete && prev == false && !celebrated.contains(sessionId)) {
      // الانتقال الوحيد المُطلق: غير مكتمل ← مكتمل، ولأول مرة للحصة.
      nextCelebrated = {...celebrated, sessionId};
      nextVisible = sessionId;
    } else if (!isComplete && nextVisible == sessionId) {
      nextVisible = null;
    }

    if (prev == isComplete &&
        identical(nextCelebrated, celebrated) &&
        nextVisible == visibleSessionId) {
      return this;
    }
    return CelebrationTracker(
      prevComplete: {...prevComplete, sessionId: isComplete},
      celebrated: nextCelebrated,
      visibleSessionId: nextVisible,
    );
  }

  /// إخفاء المستخدم للشريط — الحصة تبقى «محتفَلًا بها» فلا يعود.
  CelebrationTracker dismiss() => visibleSessionId == null
      ? this
      : CelebrationTracker(
          prevComplete: prevComplete,
          celebrated: celebrated,
        );
}
