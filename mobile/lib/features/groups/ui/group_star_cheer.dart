import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/mascot_image.dart';
import 'package:mister/features/groups/domain/star_cheer.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// شريط احتفال «النجم» عند محطات المجموعة — مرآة
/// `GroupStarCheer.tsx`: دُفّي بالنجمة + سطر الإنجاز + شرح المحطة،
/// مرة واحدة لكل محطة لكل مجموعة (تخزين محلي بمفتاح الويب نفسه)،
/// احتفال واحد لكل زيارة، ومحطات نوعٍ تأخرت بياناته تُعلَّم بصمت،
/// ومفتاح «إظهار دُفّي» في الإعدادات يحكم الشريط كله.
class GroupStarCheer extends ConsumerStatefulWidget {
  const GroupStarCheer({
    required this.teacherId,
    required this.groupId,
    required this.studentsCount,
    required this.sessionsCount,
    super.key,
  });

  final String teacherId;
  final String groupId;

  /// عدد المسجلين — null = لم تصل البيانات بعد.
  final int? studentsCount;

  /// عدد الحصص من البصمة — null = غير متاح بعد/لدور المساعد.
  final int? sessionsCount;

  @override
  ConsumerState<GroupStarCheer> createState() => _GroupStarCheerState();
}

class _GroupStarCheerState extends ConsumerState<GroupStarCheer> {
  Set<String>? _celebrated;
  GroupMilestone? _current;
  bool _shown = false;
  bool _mascotVisible = true;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  @override
  void didUpdateWidget(GroupStarCheer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.teacherId != widget.teacherId ||
        oldWidget.groupId != widget.groupId) {
      _celebrated = null;
      _current = null;
      _shown = false;
      Future.microtask(_load);
      return;
    }
    _evaluate();
  }

  Future<void> _load() async {
    try {
      final settings =
          await ref.read(settingsRepositoryProvider).get(widget.teacherId);
      _mascotVisible = settings.showMascot;
    } catch (_) {
      // مفتاح الإظهار افتراضيًا ظاهر كما الويب عند تعذر القراءة.
      _mascotVisible = true;
    }
    _celebrated = await _loadCelebrated();
    if (mounted) {
      setState(() {});
      _evaluate();
    }
  }

  Future<Set<String>> _loadCelebrated() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(
        starCheerStorageKey(widget.teacherId, widget.groupId),
      );
      if (raw == null) return {};
      final parsed = jsonDecode(raw);
      if (parsed is! List) return {};
      return {
        for (final v in parsed)
          if (v is String) v,
      };
    } catch (_) {
      // تخزين غير متاح أو قيمة فاسدة: نبدأ من الصفر بلا كسر.
      return {};
    }
  }

  Future<void> _saveCelebrated(Set<String> ids) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        starCheerStorageKey(widget.teacherId, widget.groupId),
        jsonEncode(ids.toList()),
      );
    } catch (_) {
      // التخزين غير متاح: حارس الزيارة يمنع التكرار الآن.
    }
  }

  void _evaluate() {
    final celebrated = _celebrated;
    if (celebrated == null || !mounted) return;
    final reached = reachedMilestones(
      students: widget.studentsCount,
      sessions: widget.sessionsCount,
    );
    void markAll() {
      final next = {...celebrated, for (final m in reached) m.id};
      if (next.length != celebrated.length) {
        _celebrated = next;
        _saveCelebrated(next);
      }
    }

    if (_current != null || _shown) {
      markAll();
      return;
    }
    final pick = pickStarCelebration(reached, celebrated);
    if (pick == null) return;
    setState(() {
      _shown = true;
      _current = pick;
    });
    markAll();
  }

  @override
  Widget build(BuildContext context) {
    final current = _current;
    if (!_mascotVisible || current == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.warnSoft,
        border: Border.all(color: colors.warn),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const MascotImage(pose: MascotPose.star, size: 44),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.mascot_achievement,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.warnText,
                  ),
                ),
                Text(
                  current.kind == MilestoneKind.students
                      ? l10n.groups_star_students(current.threshold)
                      : l10n.groups_star_sessions(current.threshold),
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: colors.warnText),
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Icons.close, size: 18, color: colors.warnText),
            tooltip: l10n.common_close,
            onPressed: () => setState(() => _current = null),
          ),
        ],
      ),
    );
  }
}
