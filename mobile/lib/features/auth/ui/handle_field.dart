import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/data/profile_validators.dart';
import 'package:mister/l10n/app_localizations.dart';

/// حالة فحص اسم المستخدم — مرآة `HandleCheckState` في الويب.
enum HandleCheckKind {
  idle,
  invalid,
  reserved,
  checking,
  taken,
  ready,
  dormant,
  unknown,
}

class HandleCheckState {
  const HandleCheckState(this.kind, [this.reason]);

  final HandleCheckKind kind;
  final HandleAvailabilityReason? reason;
}

/// حقل اسم المستخدم العام — مرآة `HandleField` في الويب (0085):
/// القيمة كما كُتبت مع تحويل مرئي وحيد هو الأحرف الصغيرة
/// (MR-D42 — لا نزع صامت لأي حرف)، فحص محلي فوري للصيغة/
/// المحجوز، وفحص إتاحة خادمي مؤجل 400ms. غياب دالة الفحص
/// (0085 نائمة) يخفي الحقل كله — لا حالة كاذبة.
/// [disabled] = وضع نموذج التسجيل (MR-D121): الحقل مقفول
/// بملاحظة التوليد التلقائي، بلا اقتراحات ولا فحوصات.
class HandleField extends ConsumerStatefulWidget {
  const HandleField({
    required this.controller,
    this.suggestions = const [],
    this.onCheckChange,
    this.disabled = false,
    super.key,
  });

  final TextEditingController controller;
  final List<String> suggestions;
  final ValueChanged<HandleCheckState>? onCheckChange;
  final bool disabled;

  @override
  ConsumerState<HandleField> createState() => _HandleFieldState();
}

class _HandleFieldState extends ConsumerState<HandleField> {
  HandleCheckState _check = const HandleCheckState(HandleCheckKind.idle);
  Timer? _debounce;
  int _requestSeq = 0;

  @override
  void initState() {
    super.initState();
    if (!widget.disabled && widget.controller.text.isNotEmpty) {
      _evaluate(widget.controller.text);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _setCheck(HandleCheckState next) {
    if (!mounted) return;
    setState(() => _check = next);
    widget.onCheckChange?.call(next);
  }

  void _evaluate(String raw) {
    _debounce?.cancel();
    final value = normalizeHandleInput(raw);
    if (value.isEmpty) {
      _setCheck(const HandleCheckState(HandleCheckKind.idle));
      return;
    }
    if (!isValidHandle(value)) {
      _setCheck(const HandleCheckState(HandleCheckKind.invalid));
      return;
    }
    if (isReservedHandle(value)) {
      _setCheck(const HandleCheckState(HandleCheckKind.reserved));
      return;
    }
    _setCheck(const HandleCheckState(HandleCheckKind.checking));
    final seq = ++_requestSeq;
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      try {
        final availability = await ref
            .read(handleServiceProvider)
            .checkHandleAvailability(value);
        if (!mounted || seq != _requestSeq) return;
        if (availability == null) {
          _setCheck(const HandleCheckState(HandleCheckKind.dormant));
        } else if (isAvailableReason(availability.reason)) {
          _setCheck(HandleCheckState(HandleCheckKind.ready, availability.reason));
        } else if (availability.reason == HandleAvailabilityReason.taken) {
          _setCheck(const HandleCheckState(HandleCheckKind.taken));
        } else if (availability.reason ==
            HandleAvailabilityReason.reserved) {
          _setCheck(const HandleCheckState(HandleCheckKind.reserved));
        } else {
          _setCheck(const HandleCheckState(HandleCheckKind.invalid));
        }
      } catch (_) {
        if (!mounted || seq != _requestSeq) return;
        _setCheck(const HandleCheckState(HandleCheckKind.unknown));
      }
    });
  }

  void _onChanged(String value) {
    // التحويل المرئي الوحيد: أحرف صغيرة أثناء الكتابة (MR-D42).
    final lower = value.toLowerCase();
    if (lower != value) {
      widget.controller.value = TextEditingValue(
        text: lower,
        selection: TextSelection.collapsed(offset: lower.length),
      );
    }
    _evaluate(lower);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;

    if (widget.disabled) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            label: l10n.auth_handle_label,
            controller: widget.controller,
            enabled: false,
          ),
          const SizedBox(height: 6),
          Text(
            l10n.auth_handle_auto_note,
            style: TextStyle(fontSize: 13, height: 1.6, color: colors.muted),
          ),
        ],
      );
    }

    if (_check.kind == HandleCheckKind.dormant) {
      return const SizedBox.shrink();
    }

    final (statusText, statusColor) = switch (_check.kind) {
      HandleCheckKind.checking => (l10n.auth_handle_checking, colors.muted),
      HandleCheckKind.ready => (
          _check.reason == HandleAvailabilityReason.ownReleased
              ? l10n.auth_handle_own_released
              : l10n.auth_handle_available,
          colors.okText,
        ),
      HandleCheckKind.taken => (l10n.auth_handle_taken, colors.badText),
      HandleCheckKind.reserved => (l10n.auth_handle_reserved, colors.badText),
      HandleCheckKind.invalid => (l10n.auth_handle_invalid, colors.badText),
      _ => (l10n.auth_handle_hint, colors.muted),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Directionality(
          textDirection: TextDirection.ltr,
          child: AppTextField(
            label: l10n.auth_handle_label,
            controller: widget.controller,
            hint: l10n.auth_handle_placeholder,
            onChanged: _onChanged,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          statusText,
          style: TextStyle(fontSize: 13, height: 1.6, color: statusColor),
        ),
        if (widget.suggestions.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            l10n.auth_handle_suggestions_label,
            style: TextStyle(fontSize: 13, color: colors.muted),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final suggestion in widget.suggestions)
                ActionChip(
                  label: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text('@$suggestion'),
                  ),
                  onPressed: () {
                    widget.controller.text = suggestion;
                    _evaluate(suggestion);
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }
}
