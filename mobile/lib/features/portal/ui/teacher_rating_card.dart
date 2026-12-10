// بطاقة «قيّم مدرّسك» في البوابتين — مرآة TeacherRatingCard.tsx
// (0074 — 3A-929) عند 375px: تظهر فقط لمن له تسجيل حقيقي عند
// المدرس (الحاكم RPC خادمي)، وأي خطأ في جلب التقييم الحالي يخفي
// البطاقة بصمت — سطح اختياري لا يكسر البوابة أبدًا. إعادة الإرسال
// تحدّث التقييم نفسه (upsert خادمي) فلا تكرار. View رفيع: الحالة
// والعمليات في TeacherRatingViewModel.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/features/portal/ui/teacher_rating_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// بطاقة التقييم — [mode] ولي أمر (يحتاج [studentId]) أو طالب،
/// و[rawToken] توكن رابط البوابة كما في الويب حرفيًا.
class TeacherRatingCard extends ConsumerStatefulWidget {
  const TeacherRatingCard({
    required this.mode,
    required this.rawToken,
    this.studentId,
    super.key,
  });

  final PortalAccountRole mode;
  final String rawToken;
  final String? studentId;

  @override
  ConsumerState<TeacherRatingCard> createState() => _TeacherRatingCardState();
}

class _TeacherRatingCardState extends ConsumerState<TeacherRatingCard> {
  final _commentController = TextEditingController();
  bool _hydrated = false;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  TeacherRatingArgs get _args => (
        mode: widget.mode,
        rawToken: widget.rawToken,
        studentId: widget.studentId,
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final provider = teacherRatingViewModelProvider(_args);
    final data = ref.watch(provider);
    final vm = ref.read(provider.notifier);

    // تدهور صامت كما الويب: أثناء الجلب أو عند خطئه أو غياب
    // المخطط لا تُرسم البطاقة أصلًا.
    if (!data.loaded || data.hidden) return const SizedBox.shrink();

    // تهيئة التعليق من التقييم الحالي مرة واحدة (hydrated في الويب).
    if (!_hydrated) {
      _hydrated = true;
      final comment = data.mine?.comment;
      if (comment != null) _commentController.text = comment;
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.profile_rate_title,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            l10n.profile_rate_hint,
            style: TextStyle(fontSize: 13.5, color: colors.muted),
          ),
          if (data.mine != null) ...[
            const SizedBox(height: 8),
            Text(
              l10n.profile_rate_yours_label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: colors.primary,
              ),
            ),
          ],
          const SizedBox(height: 8),
          // منتقي النجوم — مرآة StarsPicker: خمس نجوم قابلة للضغط.
          Row(
            children: [
              for (var star = 1; star <= 5; star++)
                IconButton(
                  icon: Icon(
                    star <= data.stars ? Icons.star : Icons.star_border,
                    size: 32,
                    color: star <= data.stars
                        ? colors.warn
                        : colors.muted,
                  ),
                  onPressed: () => vm.setStars(star),
                ),
            ],
          ),
          const SizedBox(height: 8),
          AppTextField(
            label: l10n.profile_rate_comment_label,
            controller: _commentController,
            hint: l10n.profile_rate_comment_placeholder,
            maxLines: 2,
          ),
          if (data.error) FieldError(message: l10n.profile_rate_err_generic),
          const SizedBox(height: 12),
          if (data.thanks)
            Text(
              l10n.profile_rate_thanks,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: colors.okText,
              ),
            )
          else
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton(
                label: data.mine != null
                    ? l10n.profile_rate_update
                    : l10n.profile_rate_submit,
                icon: Icons.send_outlined,
                loading: data.submitting,
                onPressed: data.stars == 0 || data.submitting
                    ? null
                    : () => vm.submit(_commentController.text),
              ),
            ),
        ],
      ),
    );
  }
}
