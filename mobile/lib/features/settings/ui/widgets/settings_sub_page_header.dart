import 'package:flutter/material.dart';
import 'package:mister/core/theme/app_colors.dart';

/// ترويسة صفحة إعدادات فرعية — نظير `SettingsSubPage` في الويب
/// (`src/features/settings/SettingsSubPage.tsx`): `h1` بـ`type-section`
/// (16px/700، ارتفاع سطر 1.7) وأيقونة 24px بلون primary على يساره،
/// **خارج** الكارت، وبهامش سفلي 16 (`mb-4`).
class SettingsSubPageHeader extends StatelessWidget {
  const SettingsSubPageHeader({
    required this.title,
    required this.icon,
    super.key,
  });

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 16),
      child: Row(
        children: [
          Icon(icon, size: 24, color: colors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                height: 1.7,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
