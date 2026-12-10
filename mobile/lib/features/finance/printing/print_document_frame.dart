// إطار المستند المطبوع المشترك (فاتورة/إيصال) — مرآة منطقة
// `.print-area` في الويب: ورقة بيضاء دائمًا (لا تتأثر بثيم التطبيق)،
// ترويسة الهوية (الشعار/اسم السنتر/اللهجة)، وخط الطباعة من الإعدادات
// مطبقًا على المستند كله (§9-12: الاستهلاك الفعلي لقيمة §8-4).
import 'package:flutter/material.dart';
import 'package:mister/core/widgets/app_logo.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart'
    show isValidAccent, printFontFamily;

/// لون اللهجة من نص `#RRGGBB` — غير الصالح = لون التطبيق الافتراضي.
Color _accentColor(String? raw) {
  if (raw == null || !isValidAccent(raw)) return const Color(0xFF6C5CE7);
  return Color(int.parse('FF${raw.substring(1)}', radix: 16));
}

/// ألوان الورقة الثابتة (المستند يُطبع — لا يتبع ثيم الشاشة).
abstract final class PrintPaperColors {
  static const Color ink = Color(0xFF1A1A2E);
  static const Color muted = Color(0xFF6B7280);
  static const Color line = Color(0xFFE5E7EB);
  static const Color ok = Color(0xFF15803D);
  static const Color warn = Color(0xFFB45309);

  /// ‏--bad-text / --bad في الويب (الورقة فاتحة دائمًا) — بانر «ملغاة».
  static const Color badText = Color(0xFFB91C1C);
  static const Color badBorder = Color(0x66DC2626);
}

/// غلاف المستند: خلفية بيضاء + خط الطباعة + ترويسة الهوية.
class PrintDocumentFrame extends StatelessWidget {
  const PrintDocumentFrame({
    required this.brandTitle,
    required this.logoUrl,
    required this.accentHex,
    required this.printFontKey,
    required this.child,
    super.key,
  });

  /// اسم السنتر التجاري أو اسم المدرس (سقوط الويب نفسه).
  final String brandTitle;

  /// الرابط العام للشعار المرفوع — null = شعار التطبيق الافتراضي.
  final String? logoUrl;
  final String? accentHex;
  final String? printFontKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final accent = _accentColor(accentHex);
    final family = printFontFamily(printFontKey);
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(20),
      child: DefaultTextStyle(
        style: TextStyle(
          fontFamily: family,
          fontFamilyFallback: const ['IBM Plex Sans Arabic'],
          color: PrintPaperColors.ink,
          fontSize: 14,
          height: 1.45,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                if (logoUrl != null)
                  Image.network(
                    logoUrl!,
                    height: 44,
                    width: 44,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const AppLogo(size: 44),
                  )
                else
                  const AppLogo(size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    brandTitle,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(height: 3, color: accent),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

/// صف «تسمية: قيمة» داخل المستند — التسمية رمادية والقيمة عريضة.
class PrintFieldRow extends StatelessWidget {
  const PrintFieldRow({required this.label, required this.value, super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: PrintPaperColors.muted),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// صف مبلغ داخل المستند: التسمية start والمبلغ LTR في الـend.
class PrintAmountRow extends StatelessWidget {
  const PrintAmountRow({
    required this.label,
    required this.amount,
    this.bold = false,
    this.color,
    super.key,
  });

  final String label;
  final String amount;
  final bool bold;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
      color: color,
      fontSize: bold ? 15 : 14,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(amount, style: style),
          ),
        ],
      ),
    );
  }
}
