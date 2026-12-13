import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/groups/domain/group_slots.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/groups/domain/session_resync.dart';
import 'package:mister/features/groups/ui/groups_list_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// نتيجة حفظ نموذج مجموعة: المجموعة المحفوظة + نتيجة إعادة مزامنة
/// الحصص إن تغيرت المواعيد في تعديل (الويب يعرضها توستًا).
typedef GroupFormResult = ({Group group, ResyncResult? resync});

/// يعرض ورقة مجموعة (إنشاء/تعديل) — يعيد النتيجة عند حفظ ناجح.
/// [initial] null = مجموعة جديدة؛ [groups] كل مجموعات المدرس
/// لكشف التعارض (تُجلب طازجة إن لم تُمرَّر).
Future<GroupFormResult?> showGroupFormSheet(
  BuildContext context, {
  Group? initial,
  List<Group>? groups,
}) {
  return showAppSheet<GroupFormResult>(
    context,
    child: GroupFormSheet(initial: initial, groups: groups),
  );
}

/// صف موعد قابل للتحرير — مرآة `SlotDraft` في الويب.
class _SlotDraft {
  _SlotDraft(
      {required this.day, required String time, required String duration,})
      : time = TextEditingController(text: time),
        duration = TextEditingController(text: duration);

  int day;
  final TextEditingController time;
  final TextEditingController duration;

  void dispose() {
    time.dispose();
    duration.dispose();
  }
}

/// نموذج مجموعة (جديد/تعديل) — مرآة `GroupFormSheet.tsx` حرفيًا:
/// بيانات أساسية/جدول بصفوف مواعيد متعددة (يوم + وقت + مدة لكل
/// موعد، حتى 14)/تفاصيل إضافية وروابط ملازم، أخطاء حقول تحت
/// حقولها تُمسح بأول تعديل، تحذير تعارض لا يمنع الحفظ، ملحوظة
/// السعر المستقبلي عند تغيير سعر قائمة، وإعادة مزامنة الحصص بعد
/// تعديل المواعيد (فشلها يُبتلع كما الويب فلا يكسر الحفظ).
class GroupFormSheet extends ConsumerStatefulWidget {
  const GroupFormSheet({this.initial, this.groups, super.key});

  final Group? initial;
  final List<Group>? groups;

  @override
  ConsumerState<GroupFormSheet> createState() => _GroupFormSheetState();
}

class _GroupFormSheetState extends ConsumerState<GroupFormSheet> {
  static const int _maxSlots = 14;

  late final TextEditingController _name;
  late final TextEditingController _price;
  late final TextEditingController _room;
  late final TextEditingController _capacity;
  late final TextEditingController _assistant;
  late final TextEditingController _links;
  late BillingType _billing;
  late final List<_SlotDraft> _slots;
  List<Group> _groups = const [];

  String? _nameError;
  String? _slotsError;
  String? _priceError;
  String? _capacityError;
  String? _linksError;
  String? _formError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _name = TextEditingController(text: initial?.name ?? '');
    _price = TextEditingController(
      text: initial == null ? '' : formatAmount(initial.price),
    );
    _room = TextEditingController(text: initial?.room ?? '');
    _capacity = TextEditingController(
      text: initial?.capacity == null ? '' : '${initial!.capacity}',
    );
    _assistant = TextEditingController(text: initial?.assistantName ?? '');
    _links =
        TextEditingController(text: (initial?.links ?? const []).join('\n'));
    _billing = initial?.billingType ?? BillingType.monthlyFixed;
    _slots = initial != null
        ? [
            for (final s in initial.slots)
              _SlotDraft(
                day: s.day,
                time: s.startTime,
                duration: '${s.durationMinutes}',
              ),
          ]
        : [
            _SlotDraft(
              day: DateTime.now().weekday % 7,
              time: '15:00',
              duration: '60',
            ),
          ];
    _groups = widget.groups ?? const [];
    if (widget.groups == null) {
      Future.microtask(_loadGroups);
    }
    for (final c in [_name, _price, _room, _capacity, _assistant, _links]) {
      c.addListener(_onAnyChange);
    }
    for (final s in _slots) {
      s.time.addListener(_onAnyChange);
      s.duration.addListener(_onAnyChange);
    }
  }

  Future<void> _loadGroups() async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final groups = await ref.read(groupsRepositoryProvider).list(teacherId);
      if (mounted) setState(() => _groups = groups);
    } catch (_) {
      // كشف التعارض تحذير مساعد — فشل جلبه لا يمنع النموذج.
    }
  }

  void _onAnyChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final c in [_name, _price, _room, _capacity, _assistant, _links]) {
      c.dispose();
    }
    for (final s in _slots) {
      s.dispose();
    }
    super.dispose();
  }

  List<GroupSlot> get _parsedSlots => [
        for (final s in _slots)
          GroupSlot(
            day: s.day,
            startTime: s.time.text.trim(),
            durationMinutes: int.tryParse(s.duration.text.trim()) ?? -1,
          ),
      ];

  List<GroupConflict> get _conflicts {
    final parsed = _parsedSlots
        .where((s) => s.startTime.isNotEmpty && s.durationMinutes > 0)
        .toList();
    if (parsed.isEmpty) return const [];
    return findGroupConflicts(_groups, parsed, excludeId: widget.initial?.id);
  }

  void _addSlot() {
    setState(() {
      final draft = _SlotDraft(
        day: _slots.isEmpty ? DateTime.now().weekday % 7 : _slots.last.day,
        time: '15:00',
        duration: '60',
      );
      draft.time.addListener(_onAnyChange);
      draft.duration.addListener(_onAnyChange);
      _slots.add(draft);
      _slotsError = null;
    });
  }

  void _removeSlot(int i) {
    setState(() {
      _slots.removeAt(i).dispose();
      _slotsError = null;
    });
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final parsedSlots = _parsedSlots;
    final problem = slotProblem(parsedSlots);
    final priceText = _price.text.trim();
    final priceNum = priceText.isEmpty ? 0.0 : double.tryParse(priceText);
    final linkList = _links.text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final capacityText = _capacity.text.trim();
    final capNum = capacityText.isEmpty ? null : int.tryParse(capacityText);
    setState(() {
      _nameError =
          _name.text.trim().isEmpty ? l10n.groups_form_name_required : null;
      _slotsError = switch (problem) {
        SlotProblem.empty => l10n.groups_form_days_required,
        SlotProblem.time => l10n.groups_form_slot_time_required,
        SlotProblem.duration => l10n.groups_form_duration_invalid,
        SlotProblem.durationMax => l10n.groups_form_duration_too_long,
        null => null,
      };
      _priceError = priceText.isEmpty
          ? l10n.groups_form_price_required
          : (priceNum == null || !priceNum.isFinite || priceNum < 0)
              ? l10n.groups_form_price_invalid
              : null;
      _linksError = linkList.any((l) => safeExternalUrl(l) == null)
          ? l10n.groups_form_links_invalid
          : null;
      _capacityError =
          (capacityText.isNotEmpty && (capNum == null || capNum <= 0))
              ? l10n.groups_form_capacity_invalid
              : null;
      _formError = null;
    });
    if (_nameError != null ||
        _slotsError != null ||
        _priceError != null ||
        _linksError != null ||
        _capacityError != null) {
      return;
    }
    final mirrors = slotsToMirrors(parsedSlots);
    final input = GroupInput(
      name: _name.text.trim(),
      billingType: _billing,
      price: priceNum!,
      days: mirrors.days,
      startTime: mirrors.startTime,
      durationMinutes: mirrors.durationMinutes,
      slots: parsedSlots,
      room: _room.text.trim().isEmpty ? null : _room.text.trim(),
      capacity: capNum,
      assistantName:
          _assistant.text.trim().isEmpty ? null : _assistant.text.trim(),
      links: linkList,
    );
    setState(() => _saving = true);
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final repo = ref.read(groupsRepositoryProvider);
      final initial = widget.initial;
      Group saved;
      ResyncResult? resync;
      if (initial != null) {
        final before = initial.slots;
        saved = await repo.update(teacherId, initial.id, input);
        final changed = before.length != parsedSlots.length ||
            !List.generate(before.length, (i) => before[i] == parsedSlots[i])
                .every((e) => e);
        if (changed) {
          try {
            resync = await repo.resyncSessions(teacherId, saved);
          } catch (_) {
            // فشل المزامنة يُبتلع كما الويب (.catch(() => null)) —
            // الحفظ نفسه نجح والورقة تُغلق.
            resync = null;
          }
        }
      } else {
        saved = await repo.create(teacherId, input);
      }
      ref.invalidate(groupsListViewModelProvider);
      if (mounted) {
        Navigator.of(context).pop((group: saved, resync: resync));
      }
    } on AppError catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _formError = localizeAppError(l10n, e);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _formError = l10n.groups_form_save_error;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    final initial = widget.initial;
    final priceChanged = initial != null &&
        _price.text.trim().isNotEmpty &&
        double.tryParse(_price.text.trim()) != initial.price;
    final conflicts = _conflicts;
    return AppSheetScaffold(
      title: initial != null
          ? l10n.groups_form_edit_title
          : l10n.groups_form_create_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l10n.groups_form_basic_title, style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          AppTextField(
            label: l10n.groups_form_name_label,
            controller: _name,
            hint: l10n.groups_form_name_placeholder,
            error: _nameError,
            onChanged: (_) {
              if (_nameError != null) setState(() => _nameError = null);
            },
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppSelectField<BillingType>(
                  label: l10n.groups_form_billing_label,
                  value: _billing,
                  items: [
                    for (final t in BillingType.values)
                      DropdownMenuItem(
                        value: t,
                        child: Text(billingTypeLabel(l10n, t)),
                      ),
                  ],
                  onChanged: (v) => setState(() => _billing = v ?? _billing),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppTextField(
                  label: l10n.groups_form_price_label,
                  controller: _price,
                  hint: '0',
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  error: _priceError,
                  onChanged: (_) {
                    if (_priceError != null) {
                      setState(() => _priceError = null);
                    }
                  },
                ),
              ),
            ],
          ),
          if (priceChanged) ...[
            const SizedBox(height: 6),
            Text(
              l10n.groups_form_price_future_only,
              style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            l10n.groups_form_schedule_title,
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < _slots.length; i++) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: colors.border),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.groups_form_slot_title('${i + 1}'),
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (_slots.length > 1)
                        IconButton(
                          icon: Icon(
                            Icons.delete_outline,
                            color: colors.badText,
                          ),
                          tooltip: l10n.groups_form_remove_slot,
                          onPressed: () => _removeSlot(i),
                        ),
                    ],
                  ),
                  Text(
                    l10n.groups_form_slot_day_label,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: colors.muted),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (var d = 0; d < 7; d++)
                        AppChip(
                          label: weekdayFullName(l10n, d),
                          selected: _slots[i].day == d,
                          onSelected: (_) => setState(() {
                            _slots[i].day = d;
                            _slotsError = null;
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: AppTextField(
                            label: l10n.groups_form_start_label,
                            controller: _slots[i].time,
                            hint: '15:00',
                            keyboardType: TextInputType.datetime,
                            onChanged: (_) {
                              if (_slotsError != null) {
                                setState(() => _slotsError = null);
                              }
                            },
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: AppTextField(
                          label: l10n.groups_form_duration_label,
                          controller: _slots[i].duration,
                          keyboardType: TextInputType.number,
                          onChanged: (_) {
                            if (_slotsError != null) {
                              setState(() => _slotsError = null);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (_slotsError != null) FieldError(message: _slotsError!),
          if (_slots.length < _maxSlots)
            AppButton(
              label: l10n.groups_form_add_slot,
              icon: Icons.add,
              variant: AppButtonVariant.soft,
              onPressed: _addSlot,
            ),
          const SizedBox(height: 16),
          Text(l10n.groups_form_extra_title, style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppTextField(
                  label: l10n.groups_form_room_label,
                  controller: _room,
                  hint: l10n.groups_form_room_placeholder,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppTextField(
                  label: l10n.groups_form_capacity_label,
                  controller: _capacity,
                  keyboardType: TextInputType.number,
                  error: _capacityError,
                  onChanged: (_) {
                    if (_capacityError != null) {
                      setState(() => _capacityError = null);
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: l10n.groups_form_assistant_label,
            controller: _assistant,
          ),
          const SizedBox(height: 12),
          Directionality(
            textDirection: TextDirection.ltr,
            child: AppTextArea(
              label: l10n.groups_form_links_label,
              controller: _links,
              hint: 'https://…',
              error: _linksError,
              onChanged: (_) {
                if (_linksError != null) setState(() => _linksError = null);
              },
            ),
          ),
          if (conflicts.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: colors.warnSoft,
                border: Border.all(color: colors.warn),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 20,
                        color: colors.warnText,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        l10n.groups_conflict_title,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colors.warnText,
                        ),
                      ),
                    ],
                  ),
                  for (final c in conflicts)
                    Text(
                      // ترتيب وسائط gen-l10n أبجدي: (days, name, time).
                      l10n.groups_conflict_line(
                        weekdayFullName(l10n, c.day),
                        c.groupName,
                        c.time,
                      ),
                      style: theme.textTheme.bodySmall,
                    ),
                ],
              ),
            ),
          ],
          if (_formError != null) ...[
            const SizedBox(height: 12),
            FormError(message: _formError!),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: _saving ? l10n.groups_saving : l10n.groups_form_save,
                  icon: Icons.save_outlined,
                  full: true,
                  loading: _saving,
                  onPressed: _saving ? null : _save,
                ),
              ),
              const SizedBox(width: 8),
              AppButton(
                label: l10n.groups_cancel,
                variant: AppButtonVariant.ghost,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
