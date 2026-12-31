import 'package:flutter/material.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/l10n/app_localizations.dart';

/// تسمية متغيّر قالب الإيصال بالعربي — مصدر واحد للمحرر ومنتقي
/// المتغيّرات (نظير `LABEL_BY_KEY` في `TemplateTextEditor.tsx`).
String waTemplateLabel(AppLocalizations l10n, String key) => switch (key) {
  '{guardian}' => l10n.settings_wa_var_guardian,
  '{name}' => l10n.settings_wa_var_student,
  '{period}' => l10n.settings_wa_var_period,
  '{paid}' => l10n.settings_wa_var_paid,
  '{total}' => l10n.settings_wa_var_total,
  _ => l10n.settings_wa_var_balance,
};

/// شريحة متغيّر جوه النص — نظير `CHIP_CLASS` في الويب: خلفية `soft`،
/// نص 13/600 بلون primary، حواف دائرية كاملة، وحشوة أفقية 8.
class TemplateVariableChip extends StatelessWidget {
  const TemplateVariableChip({required this.label, super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: colors.soft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          height: 1.55,
          color: colors.primary,
        ),
      ),
    );
  }
}

/// محرر نص قالب الإيصال — مرآة `TemplateTextEditor` في الويب: النص
/// الخام المخزَّن زي ما هو، لكن المعروض بيستبدل `{key}` بشريحة
/// بالكلمة العربية بس (بلا أقواس ولا أسماء إنجليزية)، والتحرير نفسه
/// على النص الخام عند التركيز.
class TemplateChipField extends StatefulWidget {
  const TemplateChipField({
    required this.label,
    required this.controller,
    super.key,
  });

  final String label;
  final TextEditingController controller;

  @override
  State<TemplateChipField> createState() => _TemplateChipFieldState();
}

class _TemplateChipFieldState extends State<TemplateChipField> {
  final _focus = FocusNode();
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus && _editing) setState(() => _editing = false);
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  static final _token = RegExp(r'\{[a-zA-Z]+\}');

  List<InlineSpan> _spans(AppLocalizations l10n) {
    final raw = widget.controller.text;
    final spans = <InlineSpan>[];
    var index = 0;
    for (final match in _token.allMatches(raw)) {
      if (match.start > index) {
        spans.add(TextSpan(text: raw.substring(index, match.start)));
      }
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: TemplateVariableChip(
            label: waTemplateLabel(l10n, match.group(0)!),
          ),
        ),
      );
      index = match.end;
    }
    if (index < raw.length) spans.add(TextSpan(text: raw.substring(index)));
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    if (_editing) {
      return Focus(
        focusNode: _focus,
        child: AppTextArea(
          label: widget.label,
          controller: widget.controller,
          maxLines: 3,
        ),
      );
    }
    return GestureDetector(
      onTap: () {
        setState(() => _editing = true);
        _focus.requestFocus();
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.borderInteractive),
        ),
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) => Text.rich(
            TextSpan(children: _spans(l10n)),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      ),
    );
  }
}
