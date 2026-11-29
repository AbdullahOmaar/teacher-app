/// نماذج التحليلات — من `src/features/analytics/api.ts` حرفيًا
/// (عقود فيز 2 v2.0 §8-3).
///
/// ملاحظة عقد: `AnalyticsRepository.fetch` يأخذ `monthStart` فقط
/// بلا مدى — بينما `fetchAnalytics` في الويب يأخذ مدى (3/6/12 شهرًا).
/// الموديل هنا هو موديل الويب نفسه (قائمة شهور + إجماليات + رؤى)؛
/// والمدى المعروض هو ما يرجعه الريبو — الواجهة تشتقه من
/// `months.length` ولا تفترض مدى معينًا.
class AnalyticsMonth {
  const AnalyticsMonth({
    required this.month,
    required this.collected,
    required this.attendanceRate,
    required this.attended,
    required this.marked,
    required this.overdue,
    required this.newStudents,
    required this.cumulativeStudents,
  });

  /// أول يوم في الشهر 'YYYY-MM-01'.
  final String month;

  /// تحصيل الشهر من view ‏`monthly_profit` (0 عند غياب الصف).
  final double collected;

  /// نسبة الحضور % — null = لا تسجيلات في الشهر (فجوة صادقة، لا صفر مضلّل).
  final double? attendanceRate;
  final int attended;
  final int marked;

  /// متأخرات حالية مستحقة عن فواتير هذا الشهر (أرصدة موجبة).
  final double overdue;

  /// طلاب أُنشئوا في هذا الشهر.
  final int newStudents;

  /// إجمالي الطلاب المنشأين حتى نهاية هذا الشهر.
  final int cumulativeStudents;
}

/// المجموعة صاحبة أعلى متأخرات حالية (رؤية).
class AnalyticsTopGroup {
  const AnalyticsTopGroup({required this.name, required this.amount});

  final String name;
  final double amount;
}

/// أكبر تغيّر تحصيل بين شهرين مكتملين متتاليين (رؤية).
class AnalyticsCollectionChange {
  const AnalyticsCollectionChange({
    required this.fromMonth,
    required this.toMonth,
    required this.pct,
    required this.delta,
  });

  final String fromMonth;
  final String toMonth;
  final int pct;
  final double delta;
}

/// الأكثر غيابًا — مجموعة أو طالب (رؤية).
class AnalyticsTopAbsence {
  const AnalyticsTopAbsence({required this.name, required this.absences});

  final String name;
  final int absences;
}

class AnalyticsInsights {
  const AnalyticsInsights({
    required this.topOverdueGroup,
    required this.biggestCollectionChange,
    required this.mostAbsentGroup,
    required this.mostAbsentStudent,
  });

  final AnalyticsTopGroup? topOverdueGroup;
  final AnalyticsCollectionChange? biggestCollectionChange;
  final AnalyticsTopAbsence? mostAbsentGroup;
  final AnalyticsTopAbsence? mostAbsentStudent;
}

class AnalyticsData {
  const AnalyticsData({
    required this.months,
    required this.totalCollected,
    required this.avgAttendance,
    required this.currentOverdue,
    required this.activeStudents,
    required this.hasAnyData,
    required this.insights,
  });

  final List<AnalyticsMonth> months;

  /// إجمالي التحصيل داخل المدى.
  final double totalCollected;

  /// متوسط الحضور المرجّح داخل المدى — null بلا تسجيلات.
  final double? avgAttendance;

  /// كل المتأخرات الحالية الآن (كل الشهور، لا المدى فقط).
  final double currentOverdue;

  /// الطلاب النشطون الآن (غير موقوفين).
  final int activeStudents;

  /// أي أثر بيانات داخل المدى أو تراكميًا — false لمدرس جديد تمامًا.
  final bool hasAnyData;

  /// أهم الرؤى الحتمية — تُشتق من نفس بيانات اللوحة.
  final AnalyticsInsights insights;
}

/// بناء الرؤى حتميًا — نقل حرفي لـ `buildInsights` في الويب:
/// أعلى متأخرات لمجموعة، وأكبر تغيّر تحصيل بين شهرين مكتملين
/// متتاليين (الشهر الحالي الجاري لا يدخل المقارنة)، وأعلى غياب.
/// دالة نقية فوق مجاميع جاهزة — بلا أي نموذج أو تخمين.
AnalyticsInsights buildAnalyticsInsights({
  required List<AnalyticsMonth> months,
  required List<AnalyticsTopGroup> overdueByGroup,
  required List<AnalyticsTopAbsence> absenceByGroup,
  required List<AnalyticsTopAbsence> absenceByStudent,
}) {
  AnalyticsTopGroup? topOverdueGroup;
  for (final g in overdueByGroup) {
    if (g.amount > 0 &&
        (topOverdueGroup == null || g.amount > topOverdueGroup.amount)) {
      topOverdueGroup = g;
    }
  }
  AnalyticsCollectionChange? biggestCollectionChange;
  final completed = months.sublist(0, months.length - 1);
  for (var i = 1; i < completed.length; i++) {
    final from = completed[i - 1];
    final to = completed[i];
    if (from.collected <= 0) continue;
    final pct =
        ((to.collected - from.collected) / from.collected * 100).round();
    if (biggestCollectionChange == null ||
        pct.abs() > biggestCollectionChange.pct.abs()) {
      biggestCollectionChange = AnalyticsCollectionChange(
        fromMonth: from.month,
        toMonth: to.month,
        pct: pct,
        delta: to.collected - from.collected,
      );
    }
  }
  AnalyticsTopAbsence? topAbsence(List<AnalyticsTopAbsence> list) {
    AnalyticsTopAbsence? best;
    for (final cur in list) {
      if (cur.absences > 0 &&
          (best == null || cur.absences > best.absences)) {
        best = cur;
      }
    }
    return best;
  }

  return AnalyticsInsights(
    topOverdueGroup: topOverdueGroup,
    biggestCollectionChange: biggestCollectionChange,
    mostAbsentGroup: topAbsence(absenceByGroup),
    mostAbsentStudent: topAbsence(absenceByStudent),
  );
}
