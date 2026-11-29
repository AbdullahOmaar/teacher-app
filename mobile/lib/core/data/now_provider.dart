import 'package:flutter_riverpod/flutter_riverpod.dart';

/// مصدر «الآن» القابل للحقن — الافتراضي ساعة النظام الحقيقية، فلا يتغير
/// أي سلوك تشغيل. اللقطات الذهبية تتجاوزه بقيمة ثابتة حتى يعرض الجدول
/// أسبوعًا مثبّتًا لا يتعفّن مع مرور الأسابيع.
final nowProvider = Provider<DateTime Function()>((ref) => DateTime.now);
