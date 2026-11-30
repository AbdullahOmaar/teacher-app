import 'package:flutter/material.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شرائح صلاحيات المساعد — مرآة `PermChips.tsx` في الويب.
/// الصلاحيات القابلة للمنح أزرار تبديل كما هي، و«عرض المالية» شيب
/// مقفل دائمًا (قفل + تعتيم + بلا تفاعل) بنفس مقاس الشقيقات،
/// وسبب القفل ملحوظة صريحة تحت الصفّ (إلا `note: false` في
/// بطاقات الأعضاء كما الويب).
///
/// ملحوظة عرض: الحدّ المتقطع في الويب بلا مقابل في Flutter
/// (لا حدود متقطعة أصلًا) — القفل والتعتيم وغياب التفاعل
/// يحملان المعنى نفسه.
class TeamPermChips extends StatelessWidget {
  const TeamPermChips({
    required this.value,
    required this.onToggle,
    this.disabled = false,
    this.note = true,
    super.key,
  });

  final MemberPermissions value;
  final ValueChanged<String> onToggle;
  final bool disabled;
  final bool note;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final chips = <(String, String, bool)>[
      (
        'can_take_attendance',
        l10n.auth_auth_perm_attendance,
        value.canTakeAttendance,
      ),
      (
        'can_manage_students',
        l10n.auth_auth_perm_students,
        value.canManageStudents,
      ),
      (
        'can_manage_groups',
        l10n.auth_auth_perm_groups,
        value.canManageGroups,
      ),
      (
        'can_manage_grades',
        l10n.auth_auth_perm_grades,
        value.canManageGrades,
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (key, label, on) in chips)
              Opacity(
                opacity: disabled ? 0.5 : 1.0,
                child: IgnorePointer(
                  ignoring: disabled,
                  child: AppChip(
                    label: label,
                    selected: on,
                    onSelected: (_) => onToggle(key),
                  ),
                ),
              ),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: colors.soft.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: colors.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock_outlined, size: 16, color: colors.muted),
                  const SizedBox(width: 6),
                  // سطر واحد كالويب — النص الطويل يُقصّ بـ«…» بدل
                  // الفيضان: بلا `Flexible` يفيض الصفّ ~29px فيُقطع
                  // القفل وبداية النص ويظهر مؤشر الفيضان في
                  // اللقطات (اختبار `zz_debug_money_narrow`).
                  Flexible(
                    child: Text(
                      l10n.auth_auth_perm_money,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppTheme.fontFamily,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        height: 1.6,
                        color: colors.muted.withValues(alpha: 0.8),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (note) ...[
          const SizedBox(height: 6),
          Text(
            l10n.settings_perm_money_locked_note,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: colors.muted),
          ),
        ],
      ],
    );
  }
}
