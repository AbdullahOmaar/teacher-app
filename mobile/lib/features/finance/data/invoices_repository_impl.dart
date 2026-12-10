// تنفيذ InvoicesRepository — أعمدة الويب حرفيًا
// (features/invoices/apiQueries.ts / apiPayments.ts / apiGenerate.ts).
// الأرصدة من view ‏invoice_balances؛ رقم الإيصال من RPC ‏next_receipt_no.
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/finance/data/invoices_repository.dart';
import 'package:mister/features/finance/domain/billing.dart';
import 'package:mister/features/finance/domain/models/invoice.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/groups/domain/models/group.dart';

class InvoicesRepositoryImpl implements InvoicesRepository {
  InvoicesRepositoryImpl(this._service);

  final SupabaseService _service;

  static const String invoiceCols =
      'id, teacher_id, student_id, group_id, period_month, created_at';
  static const String lineCols =
      'id, teacher_id, invoice_id, line_type, description, amount, reason, created_at';
  static const String balanceCols =
      'invoice_id, teacher_id, student_id, group_id, period_month, total, paid, balance, is_paid';
  static const String payCols =
      'id, teacher_id, invoice_id, amount, method, paid_on, receipt_no, reverses_payment_id, voided, created_at';

  @override
  Future<List<InvoiceListItem>> list(String teacherId) async {
    final rows = await _service.selectUnordered('invoices',
        columns: '$invoiceCols, students(name, public_code), groups(name)',
        filters: {'teacher_id': teacherId},);
    final balances = await _balancesByInvoice(teacherId);
    final items = rows.map((r) => _toListItem(r, balances)).toList();
    items.sort((a, b) {
      final byPeriod = b.periodMonth.compareTo(a.periodMonth);
      if (byPeriod != 0) return byPeriod;
      return b.createdAt.compareTo(a.createdAt);
    });
    return items;
  }

  @override
  Future<InvoiceBalance?> get(String teacherId, String invoiceId) async {
    final rows = await _service.select('invoice_balances',
        columns: balanceCols,
        filters: {'teacher_id': teacherId, 'invoice_id': invoiceId},);
    if (rows.isEmpty) return null;
    return InvoiceBalance.fromJson(rows.first);
  }

  @override
  Future<List<InvoiceListItem>> listForStudent(
      String teacherId, String studentId,) async {
    final rows = await _service.selectUnordered('invoices',
        columns: '$invoiceCols, students(name, public_code), groups(name)',
        filters: {'teacher_id': teacherId, 'student_id': studentId},);
    final balances = await _balancesByInvoice(teacherId);
    final items = rows.map((r) => _toListItem(r, balances)).toList();
    items.sort((a, b) {
      final byPeriod = b.periodMonth.compareTo(a.periodMonth);
      if (byPeriod != 0) return byPeriod;
      return b.createdAt.compareTo(a.createdAt);
    });
    return items;
  }

  @override
  Future<List<InvoiceLine>> lines(String teacherId, String invoiceId) async {
    final rows = await _service.select('invoice_lines',
        columns: lineCols,
        filters: {'teacher_id': teacherId, 'invoice_id': invoiceId},);
    return rows.map(InvoiceLine.fromJson).toList();
  }

  @override
  Future<List<Payment>> payments(String teacherId, String invoiceId) async {
    final rows = await _service.selectUnordered('payments',
        columns: payCols,
        filters: {'teacher_id': teacherId, 'invoice_id': invoiceId},);
    final items = rows.map(Payment.fromJson).toList();
    items.sort((a, b) {
      final byDate = b.paidOn.compareTo(a.paidOn);
      if (byDate != 0) return byDate;
      return b.createdAt.compareTo(a.createdAt);
    });
    return items;
  }

  @override
  Future<List<Payment>> paymentsForStudent(
      String teacherId, String studentId,) async {
    final invoices = await listForStudent(teacherId, studentId);
    final all = <Payment>[];
    for (final inv in invoices) {
      all.addAll(await payments(teacherId, inv.invoiceId));
    }
    all.sort((a, b) => b.paidOn.compareTo(a.paidOn));
    return all;
  }

  @override
  Future<({int created, int skipped})> generateMonth(
      String teacherId, String periodMonth,
      {String? studentId, double discount = 0, String? discountNote,}) async {
    // حارس الخصم السالب أولاً (MR-D43) — قبل أي قراءة أو كتابة.
    if (discount < 0) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'invoices_api_error_discount_negative',
      );
    }
    final period = _monthStart(periodMonth);
    final periodEnd = _monthEnd(period);
    final ym = period.substring(0, 7);
    final today = _today();

    // نضمن حصص الشهر مولّدة؛ فشل التوليد لا يوقف الإصدار (بدائل آمنة).
    try {
      await _service.rpc('generate_teacher_sessions',
          {'p_teacher_id': teacherId},);
    } catch (_) {
      // نتابع: العدّادات أدناه لها بدائل آمنة
    }

    final groups = await _service.select('groups',
        columns:
            'id, teacher_id, name, billing_type, price, days, start_time, duration_minutes, room, capacity, assistant_name, links, archived_at, created_at, updated_at',
        filters: {'teacher_id': teacherId},);
    final groupById = <String, Group>{
      for (final row in groups) row['id'] as String: Group.fromJson(row),
    };

    final enrRows = await _service.select('enrollments',
        columns:
            'student_id, group_id, price_override, prepaid_sessions, students!inner(paused)',
        filters: {'teacher_id': teacherId},);
    final enrollments = enrRows.where((row) {
      final students = row['students'];
      final paused = students is Map ? students['paused'] as bool? : null;
      if (paused != false) return false;
      if (studentId != null && row['student_id'] != studentId) return false;
      return true;
    }).toList();

    final existing = await _service.select('invoices',
        columns: 'student_id, group_id',
        filters: {'teacher_id': teacherId, 'period_month': period},);
    final existingKeys = {
      for (final r in existing) '${r['student_id']}|${r['group_id']}',
    };

    // عدّاد الحضور الفعلي (p/l/m) لحصص الشهر حتى اليوم.
    final attendedCount = <String, int>{};
    if (enrollments.any((e) =>
        groupById[e['group_id'] as String]?.billingType ==
        BillingType.perSessionAttended,)) {
      final upper = periodEnd.compareTo(today) < 0 ? periodEnd : today;
      if (upper.compareTo(period) >= 0) {
        final sessions = await _service.selectRange('sessions',
            columns: 'id, group_id, session_date',
            filters: {'teacher_id': teacherId, 'status': 'scheduled'},
            rangeColumn: 'session_date', from: period, to: upper,);
        final sessionGroup = <String, String>{
          for (final s in sessions) s['id'] as String: s['group_id'] as String,
        };
        final attRows = await _service.selectIn('attendance',
            columns: 'student_id, session_id',
            filters: {'teacher_id': teacherId},
            inColumn: 'status',
            inValues: ['p', 'l', 'm'],);
        for (final row in attRows) {
          final groupId = sessionGroup[row['session_id'] as String];
          if (groupId == null) continue;
          final key = "${row['student_id']}|$groupId";
          attendedCount[key] = (attendedCount[key] ?? 0) + 1;
        }
      }
    }

    // عدّاد حصص الشهر المجدولة لكل مجموعة (لنظام per_session_prepaid).
    final monthSessionCount = <String, int>{};
    final prepaidGroupIds = <String>{
      for (final e in enrollments)
        if (groupById[e['group_id'] as String]?.billingType ==
                BillingType.perSessionPrepaid &&
            e['prepaid_sessions'] == null)
          e['group_id'] as String,
    };
    if (prepaidGroupIds.isNotEmpty) {
      final sessions = await _service.selectRange('sessions',
          columns: 'group_id',
          filters: {'teacher_id': teacherId, 'status': 'scheduled'},
          rangeColumn: 'session_date', from: period, to: periodEnd,);
      for (final row in sessions) {
        final groupId = row['group_id'] as String;
        if (!prepaidGroupIds.contains(groupId)) continue;
        monthSessionCount[groupId] = (monthSessionCount[groupId] ?? 0) + 1;
      }
    }

    // البند الأساسي لتسجيل — يُحسب في التخطيط والتنفيذ معًا.
    BaseCharge? chargeFor(Map<String, dynamic> e) {
      final group = groupById[e['group_id'] as String];
      if (group == null) return null;
      final key = "${e['student_id']}|${e['group_id']}";
      final price = (e['price_override'] as num?)?.toDouble() ?? group.price;
      final prepaidQty = (e['prepaid_sessions'] as int?) ??
          (monthSessionCount[e['group_id'] as String] ??
              calendarSessionsInMonth(group.days, period));
      return baseChargeFor(BaseChargeInput(
        billingType: group.billingType,
        price: price,
        ym: ym,
        prepaidQty: prepaidQty,
        attendedCount: attendedCount[key] ?? 0,
      ),);
    }

    // تجاوز الخصم لأي بند أساسي يرفض الإصدار كله أثناء التخطيط
    // قبل أي كتابة (MR-D43 — مرآة الويب) — لا قص صامت.
    if (discount > 0) {
      for (final e in enrollments) {
        final key = "${e['student_id']}|${e['group_id']}";
        if (existingKeys.contains(key)) continue;
        final charge = chargeFor(e);
        if (charge != null && discount > charge.amount) {
          throw const AppError(
            kind: AppErrorKind.validation,
            arbKey: 'invoices_api_error_discount_exceeds_total',
          );
        }
      }
    }

    var created = 0;
    var skipped = 0;
    for (final e in enrollments) {
      final key = "${e['student_id']}|${e['group_id']}";
      if (existingKeys.contains(key)) {
        skipped += 1;
        continue;
      }
      final charge = chargeFor(e);
      if (charge == null) continue;
      // الإدراج متسلسل (لا إدراج جماعي في SupabaseService) — نفس الحالة
      // النهائية للويب؛ وفشل البنود يحذف الفاتورة (لا فاتورة بلا بنود).
      final invoiceRow = await _service.insertRow('invoices', {
        'teacher_id': teacherId,
        'student_id': e['student_id'],
        'group_id': e['group_id'],
        'period_month': period,
      });
      try {
        await _service.insertRow('invoice_lines', {
          'teacher_id': teacherId,
          'invoice_id': invoiceRow['id'],
          'line_type': 'base',
          'description': charge.descKey,
          'amount': charge.amount,
          'reason': null,
        });
        if (discount > 0) {
          final note = discountNote?.trim();
          await _service.insertRow('invoice_lines', {
            'teacher_id': teacherId,
            'invoice_id': invoiceRow['id'],
            'line_type': 'discount',
            // نص الويب حرفيًا (apiDiscountDesc/apiDiscountFallback) —
            // الوصف يُخزَّن نصًا كما يكتبه الويب.
            'description':
                'خصم (${note != null && note.isNotEmpty ? note : 'خصم خاص'})',
            'amount': -discount,
            'reason': note != null && note.isNotEmpty ? note : null,
          });
        }
      } catch (err) {
        await _service.deleteRow('invoices',
            filters: {'teacher_id': teacherId, 'id': invoiceRow['id']},);
        rethrow;
      }
      created += 1;
    }
    return (created: created, skipped: skipped);
  }

  @override
  Future<Payment> createPayment(
      String teacherId, String invoiceId, PaymentInput input,) async {
    if (!(input.amount > 0)) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'invoices_api_error_payment_amount',
      );
    }
    // حارس الدفع الزائد (3A-910): المبلغ لا يتجاوز الرصيد الحي للفاتورة
    // من view ‏invoice_balances — يُفحص قبل حجز رقم الإيصال حتى لا
    // يحترق رقم على رفض تحقق. المقارنة بالقرش.
    final balance = await get(teacherId, invoiceId);
    final remaining = balance?.balance ?? 0;
    if ((input.amount * 100).round() > (remaining * 100).round()) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'invoices_api_error_payment_exceeds_balance',
      );
    }
    final receiptNo = await _service.rpcScalar<String>('next_receipt_no', {
      'p_teacher_id': teacherId,
      'p_date': input.paidOn,
    });
    if (receiptNo == null) {
      throw AppError.unknown();
    }
    final row = await _service.insertRow('payments', {
      'teacher_id': teacherId,
      'invoice_id': invoiceId,
      'amount': input.amount,
      'method': paymentMethodToDb(input.method),
      'paid_on': input.paidOn,
      'receipt_no': receiptNo,
    });
    return Payment.fromJson(row);
  }

  @override
  Future<Payment> voidPayment(String teacherId, Payment payment) async {
    final today = _today();
    final receiptNo = await _service.rpcScalar<String>('next_receipt_no', {
      'p_teacher_id': teacherId,
      'p_date': today,
    });
    if (receiptNo == null) {
      throw AppError.unknown();
    }
    final row = await _service.insertRow('payments', {
      'teacher_id': teacherId,
      'invoice_id': payment.invoiceId,
      'amount': -payment.amount,
      'method': paymentMethodToDb(payment.method),
      'paid_on': today,
      'receipt_no': receiptNo,
      'reverses_payment_id': payment.id,
    });
    await _service.updateRow('payments', {'voided': true},
        filters: {'teacher_id': teacherId, 'id': payment.id},);
    return Payment.fromJson(row);
  }

  @override
  Future<double> applyAttendanceAdjustment(
      String teacherId, InvoiceListItem invoice,
      {required String sessionId,
      required String sessionDate,
      required String newStatus,
      required String reason,}) async {
    if (reason.trim().isEmpty) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'invoices_api_error_adjustment_reason',
      );
    }
    // نفس خطوات الويب (apiAdjustments.ts) حرفيًا: السعر الفعّال من
    // التسجيل (price_override وإلا سعر المجموعة)؛ الدلتا = (حضر الجديد
    // ؟ 1 : 0) − (حضر القديم ؟ 1 : 0) × السعر؛ تحديث حالة الحضور
    // نفسها (مع الحفاظ على الواجب والتمييز)؛ ثم بند تسوية فقط إن
    // الدلتا ≠ 0.
    final enrRows = await _service.select('enrollments',
        columns: 'price_override, groups(price)',
        filters: {
          'teacher_id': teacherId,
          'student_id': invoice.studentId,
          'group_id': invoice.groupId ?? '',
        },);
    double price = 0;
    if (enrRows.isNotEmpty) {
      final row = enrRows.first;
      final groups = row['groups'];
      final groupPrice =
          groups is Map ? (groups['price'] as num?)?.toDouble() ?? 0.0 : 0.0;
      price = (row['price_override'] as num?)?.toDouble() ?? groupPrice;
    }
    final attRows = await _service.select('attendance',
        columns: 'status, homework_done, starred',
        filters: {
          'teacher_id': teacherId,
          'session_id': sessionId,
          'student_id': invoice.studentId,
        },);
    final oldStatus =
        attRows.isEmpty ? 'a' : attRows.first['status'] as String;
    final homeworkDone =
        attRows.isEmpty ? false : attRows.first['homework_done'] as bool? ?? false;
    final starred =
        attRows.isEmpty ? false : attRows.first['starred'] as bool? ?? false;
    final delta = (_isAttended(newStatus) ? 1 : 0) -
        (_isAttended(oldStatus) ? 1 : 0);
    final deltaAmount = delta * price;
    await _service.upsertRow('attendance', {
      'teacher_id': teacherId,
      'session_id': sessionId,
      'student_id': invoice.studentId,
      'status': newStatus,
      'homework_done': homeworkDone,
      'starred': starred,
    }, onConflict: 'session_id,student_id',);
    if (deltaAmount != 0) {
      await _service.insertRow('invoice_lines', {
        'teacher_id': teacherId,
        'invoice_id': invoice.invoiceId,
        'line_type': 'adjustment',
        'description': 'تسوية حصة $sessionDate',
        'amount': deltaAmount,
        'reason': reason.trim(),
      });
    }
    return deltaAmount;
  }

  bool _isAttended(String status) =>
      status == 'p' || status == 'l' || status == 'm';

  Future<Map<String, InvoiceBalance>> _balancesByInvoice(
      String teacherId,) async {
    final rows = await _service.select('invoice_balances',
        columns: balanceCols, filters: {'teacher_id': teacherId},);
    return {
      for (final row in rows)
        row['invoice_id'] as String: InvoiceBalance.fromJson(row),
    };
  }

  InvoiceListItem _toListItem(
      Map<String, dynamic> row, Map<String, InvoiceBalance> balances,) {
    final balance = balances[row['id'] as String];
    final students = row['students'];
    final groups = row['groups'];
    final studentName =
        students is Map ? students['name'] as String? ?? '—' : '—';
    final studentCode =
        students is Map ? students['public_code'] as String? ?? '' : '';
    final groupName = groups is Map ? groups['name'] as String? ?? '' : '';
    return InvoiceListItem(
      invoiceId: row['id'] as String,
      teacherId: row['teacher_id'] as String,
      studentId: row['student_id'] as String,
      groupId: row['group_id'] as String?,
      periodMonth: row['period_month'] as String,
      total: balance?.total ?? 0,
      paid: balance?.paid ?? 0,
      balance: balance?.balance ?? 0,
      isPaid: balance?.isPaid ?? false,
      createdAt: DateTime.parse(row['created_at'] as String),
      studentName: studentName,
      studentCode: studentCode,
      groupName: groupName,
    );
  }

  String _monthStart(String periodMonth) {
    // يقبل 'YYYY-MM' أو 'YYYY-MM-DD' — الناتج أول يوم في الشهر.
    final parts = periodMonth.split('-');
    return '${parts[0]}-${parts[1]}-01';
  }

  String _monthEnd(String period) {
    final parts = period.split('-');
    final year = int.parse(parts[0]);
    final month = int.parse(parts[1]);
    final lastDay = DateTime(year, month + 1, 0).day;
    return '$year-${month.toString().padLeft(2, '0')}-${lastDay.toString().padLeft(2, '0')}';
  }

  String _today() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }
}
