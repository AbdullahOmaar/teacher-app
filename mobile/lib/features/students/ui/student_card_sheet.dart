import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/features/finance/printing/document_print_service.dart';
import 'package:mister/features/students/domain/models/student.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:qr/qr.dart';

/// الكارت الرقمي — مرآة StudentCard: QR حقيقي محتواه كود الطالب
/// وحده، تدرّج نيلي افتراضي، وطباعة عبر خدمة طباعة المستندات.
Future<void> showStudentCardSheet(
  BuildContext context, {
  required Student student,
  required List<String> groupNames,
}) {
  return showAppSheet<void>(
    context,
    child: _StudentCardSheet(student: student, groupNames: groupNames),
  );
}

class _StudentCardSheet extends ConsumerWidget {
  const _StudentCardSheet({required this.student, required this.groupNames});

  final Student student;
  final List<String> groupNames;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final boundaryKey = GlobalKey();
    final meta = [
      if (student.grade != null && student.grade!.isNotEmpty) student.grade!,
      if (student.school != null && student.school!.isNotEmpty)
        student.school!,
    ].join(' · ');
    return AppSheetScaffold(
      title: l10n.students_card_label,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          RepaintBoundary(
            key: boundaryKey,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: const LinearGradient(
                  colors: [Color(0xFF312E81), Color(0xFF4338CA)],
                ),
              ),
              child: Column(
                children: [
                  Text(
                    l10n.students_card_student_card_label(student.name),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: CustomPaint(
                      size: const Size(180, 180),
                      painter: _QrPainter(student.publicCode),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    student.publicCode,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (meta.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      meta,
                      style: const TextStyle(color: Colors.white70),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    l10n.students_card_groups_label(
                      groupNames.isEmpty
                          ? '—'
                          : groupNames.join(l10n.students_name_separator),
                    ),
                    style: const TextStyle(color: Colors.white70),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          AppButton(
            label: l10n.students_card_print_btn,
            icon: Icons.print_outlined,
            full: true,
            onPressed: () async {
              final ok =
                  await ref.read(documentPrintServiceProvider).printCaptured(
                        boundaryKey,
                        paper: PrintPaper.a4,
                        documentName: student.publicCode,
                      );
              if (!ok && context.mounted) {
                showAppToast(context, l10n.students_card_print_failed);
              }
            },
          ),
        ],
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.data);

  final String data;

  @override
  void paint(Canvas canvas, Size size) {
    final code = QrCode.fromData(
      data: data,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    );
    final image = QrImage(code);
    final count = image.moduleCount;
    final cell = size.width / count;
    final paint = Paint()..color = Colors.black;
    for (var y = 0; y < count; y++) {
      for (var x = 0; x < count; x++) {
        if (image.isDark(y, x)) {
          canvas.drawRect(
            Rect.fromLTWH(x * cell, y * cell, cell + 0.5, cell + 0.5),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.data != data;
}
