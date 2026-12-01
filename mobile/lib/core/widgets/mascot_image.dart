// صورة دُفّي الثابتة — أوضاع `Mascot` في الويب (ملفات webp ثابتة
// من `src/assets/mascot` حرفيًا). تُستخدم في معرض المعاينة
// (قراءة فقط) داخل بطاقة التميمة في الإعدادات — F3-T15.
// الأوضاع المتحركة (Lottie) لا مقابل لها في الموبايل.
import 'package:flutter/material.dart';

/// أوضاع دُفّي المسجلة — أسماؤها تطابق أسماء ملفات الأصول.
enum MascotPose {
  welcome,
  celebrate,
  attendance,
  empty,
  alert,
  success,
  thinking,
  oops,
  inspector,
  writing,
  explaining,
  star,
}

class MascotImage extends StatelessWidget {
  const MascotImage({required this.pose, this.size = 52, super.key});

  final MascotPose pose;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/mascot/${pose.name}.webp',
      width: size,
      height: size,
      fit: BoxFit.contain,
      // فشل فكّ ترميز أي وضعية (بيئة اختبار/أصل تالف) = أيقونة
      // بديلة مصممة، لا كسر تخطيط أبدًا.
      errorBuilder: (context, error, stackTrace) => SizedBox(
        width: size,
        height: size,
        child: const Icon(Icons.pets_rounded),
      ),
    );
  }
}
