import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/attendance/domain/qr_attendance.dart';
import 'package:mister/features/attendance/ui/attendance_session_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// ماسح QR لتسجيل الحضور عند الباب — مرآة `QrScannerSheet.tsx` في
/// الويب عند 375px: ترويسة بالحصة وعدّاد حي، منطقة كاميرا بإطار
/// توجيه، تغذية راجعة فورية لكل كود، إدخال يدوي بديل، ورجوع للقائمة.
///
/// فجوة اعتماد مسماة: لا حزمة كاميرا/مسح في pubspec بعد (الويب
/// يستخدم @zxing/browser) — منطقة الكاميرا تعرض حالة «غير متاحة»
/// المصممة بنص الويب حرفيًا مع زر إعادة محاولة، والإدخال اليدوي
/// يعمل كاملًا فوق منطق QrAttendance النقي (تطبيع/مطابقة/كبح
/// تكرار 3 ثوانٍ) وبنفس دلالات handleScan. إضافة اعتماد كاميرا
/// (mobile_scanner مثلًا) قرار منفصل يربط الإطارات بـ[_acceptCode]
/// كما هي.
class QrScannerSheet extends ConsumerStatefulWidget {
  const QrScannerSheet({
    required this.sessionId,
    required this.sessionLabel,
    required this.onScan,
    super.key,
  });

  final String sessionId;

  /// اسم المجموعة + تاريخ الحصة ووقتها أعلى الماسح.
  final String sessionLabel;

  final Future<ScanOutcome> Function(String raw) onScan;

  @override
  ConsumerState<QrScannerSheet> createState() => _QrScannerSheetState();
}

class _QrScannerSheetState extends ConsumerState<QrScannerSheet> {
  ({String code, int atMs})? _lastScan;
  ScanOutcome? _feedback;
  int _feedbackSeq = 0;
  Timer? _feedbackTimer;
  bool _manualOpen = false;
  final _manualController = TextEditingController();

  static const _feedbackMs = 2800;

  @override
  void dispose() {
    _feedbackTimer?.cancel();
    _manualController.dispose();
    super.dispose();
  }

  Future<void> _acceptCode(String raw) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (!QrAttendance.shouldAcceptScan(_lastScan, raw, nowMs: nowMs)) {
      return;
    }
    final code = QrAttendance.normalizeScannedCode(raw);
    if (code == null) return;
    _lastScan = (code: code, atMs: nowMs);
    final outcome = await widget.onScan(raw);
    if (!mounted) return;
    // اهتزاز الويب: نجاح 60ms، كود غير معروف نمط ثلاثي.
    if (outcome is ScanMarked) {
      unawaited(HapticFeedback.mediumImpact());
    } else if (outcome is ScanUnknown) {
      unawaited(HapticFeedback.heavyImpact());
    }
    setState(() {
      _feedback = outcome;
      _feedbackSeq++;
    });
    _feedbackTimer?.cancel();
    _feedbackTimer = Timer(
      const Duration(milliseconds: _feedbackMs),
      () {
        if (mounted) setState(() => _feedback = null);
      },
    );
  }

  void _submitManual() {
    final code = _manualController.text;
    if (code.trim().isEmpty) return;
    unawaited(_acceptCode(code));
    _manualController.clear();
  }

  String _feedbackText(AppLocalizations l10n, ScanOutcome outcome) {
    return switch (outcome) {
      ScanMarked(:final studentName) =>
        l10n.attendance_feedback_marked(studentName),
      ScanAlready(:final studentName) =>
        l10n.attendance_feedback_already(studentName),
      ScanUnknown(:final code) => l10n.attendance_feedback_unknown(code),
      ScanCancelled() => l10n.attendance_feedback_cancelled,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final feedback = _feedback;
    // عدّاد حي من نفس حالة الحضور — يتحدث مع كل مسح ناجح (الويب).
    final sessionState =
        ref.watch(attendanceSessionViewModelProvider(widget.sessionId));
    final (done, total) = switch (sessionState) {
      UiData<AttendanceSessionData>(:final value) =>
        (value.doneCount, value.rows.length),
      _ => (0, 0),
    };
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            // الترويسة: الحصة الحالية + عدّاد + إغلاق.
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 12),
              child: Row(
                children: [
                  const Icon(Icons.qr_code_scanner, color: Colors.white),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.attendance_scanner_title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          widget.sessionLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.7),
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      12,
                      6,
                      12,
                      6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      l10n.attendance_scanned_count('$done', '$total'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    tooltip: l10n.attendance_close_scanner_aria,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            // منطقة الكاميرا: حالة غير متاحة مصممة (فجوة الاعتماد).
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 0),
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 420),
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      16,
                      16,
                      16,
                      16,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.no_photography_outlined, size: 40),
                        const SizedBox(height: 8),
                        Text(
                          l10n.attendance_camera_unavailable,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          // إعادة المحاولة تعيد عرض الحالة نفسها ما دام
                          // اعتماد الكاميرا غائبًا — لا خطأ خام أبدًا.
                          onPressed: () => setState(() {}),
                          icon: const Icon(Icons.photo_camera_outlined),
                          label: Text(l10n.attendance_camera_retry),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // التغذية الراجعة الفورية + البدائل.
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 52,
                    child: feedback == null
                        ? Center(
                            child: Text(
                              l10n.attendance_scanner_hint_manual,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.7),
                                fontSize: 13.5,
                              ),
                            ),
                          )
                        : Container(
                            key: ValueKey(_feedbackSeq),
                            padding: const EdgeInsetsDirectional.fromSTEB(
                              12,
                              10,
                              12,
                              10,
                            ),
                            decoration: BoxDecoration(
                              color: feedback is ScanMarked
                                  ? const Color(0xFFE3F4E5)
                                  : feedback is ScanAlready
                                      ? const Color(0xFFE8EAF6)
                                      : const Color(0xFFFBE4E4),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  feedback is ScanMarked
                                      ? Icons.check_circle_outline
                                      : Icons.warning_amber_outlined,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _feedbackText(l10n, feedback),
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.black87,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                  const SizedBox(height: 10),
                  if (_manualOpen)
                    Row(
                      children: [
                        Expanded(
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: TextField(
                              controller: _manualController,
                              autofocus: true,
                              textCapitalization:
                                  TextCapitalization.characters,
                              autocorrect: false,
                              decoration: InputDecoration(
                                hintText:
                                    l10n.attendance_manual_code_placeholder,
                                filled: true,
                                fillColor: Colors.white,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onSubmitted: (_) => _submitManual(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.icon(
                          onPressed: _submitManual,
                          icon: const Icon(Icons.check),
                          label: Text(l10n.attendance_mark_present_action),
                        ),
                      ],
                    )
                  else
                    OutlinedButton.icon(
                      onPressed: () => setState(() => _manualOpen = true),
                      icon: const Icon(Icons.keyboard_outlined),
                      label: Text(l10n.attendance_manual_entry),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.25),
                        ),
                        minimumSize: const Size.fromHeight(48),
                      ),
                    ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.chevron_right),
                    label: Text(l10n.attendance_back_to_list),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white.withValues(alpha: 0.85),
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.25),
                      ),
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
