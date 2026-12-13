/// منطق احتفالات «النجم» عند محطات المجموعات — مرآة
/// `src/features/groups/starCheer.ts` حرفيًا (خطة الهوية P-12):
/// يُشتق من بيانات موجودة أصلاً (عدد المسجلين + عدد الحصص من
/// البصمة) — لا استعلامات جديدة. «مرة واحدة لكل محطة لكل مجموعة»
/// تُحفظ محليًا بمفتاح مدرس+مجموعة؛ وعند عرض احتفال تُعلَّم كل
/// المحطات المحققة لحظتها دفعة واحدة فلا فيض احتفالات متتالية.
enum MilestoneKind { students, sessions }

class GroupMilestone {
  const GroupMilestone({
    required this.id,
    required this.kind,
    required this.threshold,
  });

  final String id;
  final MilestoneKind kind;
  final int threshold;
}

/// المحطات المعرفة — ترتيب تصاعدي داخل كل نوع (كما الويب).
const List<GroupMilestone> groupMilestones = [
  GroupMilestone(
      id: 'students-10', kind: MilestoneKind.students, threshold: 10,),
  GroupMilestone(
      id: 'students-25', kind: MilestoneKind.students, threshold: 25,),
  GroupMilestone(
      id: 'students-50', kind: MilestoneKind.students, threshold: 50,),
  GroupMilestone(
      id: 'sessions-10', kind: MilestoneKind.sessions, threshold: 10,),
  GroupMilestone(
      id: 'sessions-30', kind: MilestoneKind.sessions, threshold: 30,),
];

/// المحطات المحققة من الإحصاءات الحالية — نوع بلا بيانات (null)
/// لا يُقيَّم (مرآة `reachedMilestones`).
List<GroupMilestone> reachedMilestones({
  required int? students,
  required int? sessions,
}) {
  return [
    for (final m in groupMilestones)
      if ((m.kind == MilestoneKind.students ? students : sessions) != null &&
          (m.kind == MilestoneKind.students ? students! : sessions!) >=
              m.threshold)
        m,
  ];
}

/// اختيار احتفال النجم التالي: أعلى محطة محققة لم يُحتفل بها بعد
/// (الأعلى عتبة؛ وعند التعادل طلاباً قبل حصصاً) — مرآة
/// `pickStarCelebration`. null = لا جديد.
GroupMilestone? pickStarCelebration(
  List<GroupMilestone> reached,
  Set<String> celebrated,
) {
  GroupMilestone? best;
  for (final m in reached) {
    if (celebrated.contains(m.id)) continue;
    if (best == null ||
        m.threshold > best.threshold ||
        (m.threshold == best.threshold &&
            m.kind == MilestoneKind.students &&
            best.kind == MilestoneKind.sessions)) {
      best = m;
    }
  }
  return best;
}

/// مفتاح تخزين «احتُفل بها» — مرآة `starCheerStorageKey` في الويب
/// حرفيًا (تفضيل جهاز في SharedPreferences، لا جلسة ولا سر).
String starCheerStorageKey(String teacherId, String groupId) =>
    'teacher-app-star-cheer:$teacherId:$groupId';
