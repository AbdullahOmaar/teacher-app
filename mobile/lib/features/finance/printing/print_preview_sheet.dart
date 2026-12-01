// شيت معاينة الطباعة — مرآة سلوك شيت الإيصال في الويب: تبديل
// الورق (A4/حراري 80mm) يعيد تشكيل المستند، وزر الطباعة يرسله
// لطباعة النظام. الفشل رسالة مصممة (لا خطأ خام أبدًا).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/features/finance/printing/document_print_service.dart';
import 'package:mister/l10n/app_localizations.dart';

/// يفتح شيت المعاينة لمستند جاهز (إيصال/فاتورة).
Future<void> showPrintPreviewSheet(
  BuildContext context, {
  required String title,
  required String printLabel,
  required String documentName,
  required Widget document,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => PrintPreviewSheet(
      title: title,
      printLabel: printLabel,
      documentName: documentName,
      document: document,
    ),
  );
}

class PrintPreviewSheet extends ConsumerStatefulWidget {
  const PrintPreviewSheet({
    required this.title,
    required this.printLabel,
    required this.documentName,
    required this.document,
    super.key,
  });

  final String title;
  final String printLabel;
  final String documentName;

  /// المستند بعرضه الطبيعي — يُعاد بناؤه عند تبديل الورق عبر
  /// `RepaintBoundary` ثابتة المفتاح.
  final Widget document;

  @override
  ConsumerState<PrintPreviewSheet> createState() => _PrintPreviewSheetState();
}

class _PrintPreviewSheetState extends ConsumerState<PrintPreviewSheet> {
  final _boundaryKey = GlobalKey();
  PrintPaper _paper = PrintPaper.a4;
  bool _printing = false;

  Future<void> _print() async {
    setState(() => _printing = true);
    final ok = await ref.read(documentPrintServiceProvider).printCaptured(
          _boundaryKey,
          paper: _paper,
          documentName: widget.documentName,
        );
    if (!mounted) return;
    setState(() => _printing = false);
    if (!ok) {
      showAppToast(
        context,
        AppLocalizations.of(context).invoices_print_failed,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            AppChipRow(
              children: [
                AppChip(
                  label: l10n.invoices_sheet_paper_a4,
                  selected: _paper == PrintPaper.a4,
                  onSelected: (_) => setState(() => _paper = PrintPaper.a4),
                ),
                AppChip(
                  label: l10n.invoices_sheet_paper_thermal,
                  selected: _paper == PrintPaper.thermal80,
                  onSelected: (_) =>
                      setState(() => _paper = PrintPaper.thermal80),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Flexible(
              child: Container(
                color: colors.surfaceContainerHighest,
                padding: const EdgeInsets.all(12),
                child: SingleChildScrollView(
                  child: Center(
                    child: SizedBox(
                      width: _paper == PrintPaper.a4 ? 620 : 302,
                      child: RepaintBoundary(
                        key: _boundaryKey,
                        child: widget.document,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            AppButton(
              label: widget.printLabel,
              icon: Icons.print_outlined,
              full: true,
              loading: _printing,
              onPressed: _printing ? null : _print,
            ),
          ],
        ),
      ),
    );
  }
}
