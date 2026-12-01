// طباعة المستندات عبر طباعة النظام — عقود v3.10 §9-12: فاتورة/
// إيصال يُطبعان من حوار طباعة النظام نفسه، بلا أي مكتبة طباعة
// سحابية. المستند ودجت فلاتر (تخطيط عربي سليم + خط الطباعة من
// الإعدادات) تُلتقط صورتها بدقة عالية وتُوضَع في PDF بالحجم
// المطلوب (A4 أو حراري 80mm) — مرآة دور `.print-area` + ‏`window.print()`
// في الويب بما يناسب الموبايل.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// ورق الطباعة — خيارا شيت الإيصال في الويب حرفيًا.
enum PrintPaper { a4, thermal80 }

abstract interface class DocumentPrintService {
  /// يطبع محتوى `RepaintBoundary` المربوطة بالمفتاح. يعيد false عند
  /// أي فشل (إلغاء المستخدم/غياب الحدود/خطأ نظام) — لا يرمي أبدًا؛
  /// المتصل يعرض رسالة مصممة.
  Future<bool> printCaptured(
    GlobalKey boundaryKey, {
    required PrintPaper paper,
    required String documentName,
  });
}

class DocumentPrintServiceImpl implements DocumentPrintService {
  const DocumentPrintServiceImpl();

  @override
  Future<bool> printCaptured(
    GlobalKey boundaryKey, {
    required PrintPaper paper,
    required String documentName,
  }) async {
    try {
      final boundary = boundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return false;
      final image = await boundary.toImage(pixelRatio: 3);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return false;
      final png = byteData.buffer.asUint8List();
      final aspect = image.width / image.height;
      return await Printing.layoutPdf(
        name: documentName,
        onLayout: (format) async => _buildPdf(png, aspect, paper),
      );
    } catch (_) {
      return false;
    }
  }

  /// PDF من صفحة واحدة بصورة المستند: A4 بحواف قياسية، أو حراري
  /// 80mm بارتفاع يتبع نسبة أبعاد المستند (لا قصّ ولا تمديد).
  Future<Uint8List> _buildPdf(
    Uint8List png,
    double aspect,
    PrintPaper paper,
  ) async {
    final doc = pw.Document();
    final pwImage = pw.MemoryImage(png);
    if (paper == PrintPaper.a4) {
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(36),
          build: (context) => pw.Center(
            child: pw.Image(pwImage, fit: pw.BoxFit.contain),
          ),
        ),
      );
    } else {
      const width = 80 * PdfPageFormat.mm;
      final height = width / aspect;
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat(
            width,
            height,
            marginAll: 4 * PdfPageFormat.mm,
          ),
          build: (context) => pw.Image(pwImage, fit: pw.BoxFit.contain),
        ),
      );
    }
    return doc.save();
  }
}

/// وهمي للاختبارات والوضع الوهمي: يسجّل الطلبات ولا يطبع فعليًا.
class FakeDocumentPrintService implements DocumentPrintService {
  FakeDocumentPrintService({this.result = true});

  bool result;
  final List<({PrintPaper paper, String documentName})> calls = [];

  @override
  Future<bool> printCaptured(
    GlobalKey boundaryKey, {
    required PrintPaper paper,
    required String documentName,
  }) async {
    calls.add((paper: paper, documentName: documentName));
    return result;
  }
}
