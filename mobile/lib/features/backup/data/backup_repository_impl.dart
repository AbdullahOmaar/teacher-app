import 'dart:convert';

import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/backup/data/backup_repository.dart';
import 'package:mister/features/backup/domain/backup_builders.dart';
import 'package:mister/features/backup/domain/models/backup.dart';
import 'package:mister/features/backup/domain/models/backup_import.dart';
import 'package:mister/features/grades/domain/models/assessment.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/students/domain/models/student.dart';
import 'package:mister/l10n/app_localizations.dart';

/// أول صف أو null — بديل `package:collection` (غير معتمدة مباشرة
/// في pubspec) لتفادي lint ‏`depend_on_referenced_packages`.
Map<String, dynamic>? _firstRow(List<Map<String, dynamic>> rows) =>
    rows.isEmpty ? null : rows.first;

/// التنفيذ الحقيقي للنسخ والاستيراد — عقود v3.2 §9-2 + §8-7 (F3-T3 —
/// قرار مدير #117: التصدير الحقيقي + الاستيراد في كلاس واحد؛ فالتصدير
/// الحي شرط مسبق لاختبار الاستيراد ذهابًا وإيابًا).
///
/// مرآة الويب حرفيًا (`apiBackup.ts` + `apiExport.ts` + `apiSettings.ts`):
/// التصدير بأعمدة `BACKUP_TABLES` حرفيًا وتصفح 1000 صف/صفحة؛ والاستيراد
/// إضافي فقط (الموجود بنفس الهوية يُتخطى — بلا حذف/استبدال) مع دمج
/// الإعدادات أولًا بالحقول التسعة، وقواعد إعادة الربط الست، والمرور
/// الثاني للمراجع المؤجلة، وتنظيف التنبيهات المولَّدة أثناء الاستيراد
/// نفسه، وترتيب الدفعات (الأصليات أولًا — تريجر 0089).
///
/// ملحوظة: البناء نفسه لا يحدّث `last_export_at` أبدًا — اللمس منفصل
/// (`touchLastExportAt`) يستدعيه الفيوموديل بعد نجاح المشاركة فقط،
/// والاستيراد لا يمسّه إطلاقًا (تحضير F3-T3 §7).
class BackupRepositoryImpl implements BackupRepository {
  BackupRepositoryImpl(
    this._service,
    this._l10n, {
    DateTime Function()? nowFn,
  }) : _nowFn = nowFn ?? DateTime.now;

  final SupabaseService _service;
  final AppLocalizations _l10n;
  final DateTime Function() _nowFn;

  static const int _pageSize = 1000;

  /// قراءة مُصفّحة كاملة — مرآة `fetchPaged` في الويب (1000 صف/صفحة؛
  /// الترتيب `created_at` تصاعديًا، أو أول حقل هوية للجدولين بلاه).
  Future<List<Map<String, dynamic>>> _fetchPaged(
    String table, {
    required List<String> columns,
    required String orderColumn,
    required String teacherId,
  }) async {
    final out = <Map<String, dynamic>>[];
    var from = 0;
    for (;;) {
      final page = await _service.selectPaged(
        table,
        columns: columns.join(', '),
        filters: {'teacher_id': teacherId},
        orderColumn: orderColumn,
        from: from,
        to: from + _pageSize - 1,
      );
      out.addAll(page);
      if (page.length < _pageSize) break;
      from += _pageSize;
    }
    return out;
  }

  Future<List<Map<String, dynamic>>> _fetchTable(
    BackupTableSpec spec, {
    required String teacherId,
    List<String>? columns,
  }) =>
      _fetchPaged(
        spec.key,
        columns: columns ?? spec.columns,
        orderColumn: spec.columns.contains('created_at')
            ? 'created_at'
            : spec.pk.first,
        teacherId: teacherId,
      );

  Future<Map<String, dynamic>?> _fetchSettingsRow(String teacherId) async {
    final rows = await _service.select(
      'teacher_settings',
      columns: settingsColumns.join(', '),
      filters: {'teacher_id': teacherId},
    );
    return _firstRow(rows);
  }

  @override
  Future<BackupDownload> exportJson(String teacherId) async {
    final data = <String, dynamic>{
      'teacher_settings': await _fetchSettingsRow(teacherId),
    };
    var rowCount = 0;
    for (final spec in backupTables) {
      final rows = await _fetchTable(spec, teacherId: teacherId);
      data[spec.key] = rows;
      rowCount += rows.length;
    }
    final file = {
      'format': backupFormat,
      'version': backupVersion,
      'exported_at': _nowFn().toUtc().toIso8601String(),
      'teacher_id': teacherId,
      'data': data,
    };
    return BackupDownload(
      filename: backupFileName(_nowFn()),
      content: const JsonEncoder.withIndent('  ').convert(file),
      rowCount: rowCount,
      tableCount: backupTables.length,
    );
  }

  @override
  Future<CsvDownload> exportCsv(String teacherId, CsvKind kind) async {
    final rows = switch (kind) {
      CsvKind.students => await _buildStudentsCsv(teacherId),
      CsvKind.invoices => await _buildInvoicesCsv(teacherId),
      CsvKind.payments => await _buildPaymentsCsv(teacherId),
      CsvKind.attendance => await _buildAttendanceCsv(teacherId),
      CsvKind.scores => await _buildScoresCsv(teacherId),
      CsvKind.expenses => await _buildExpensesCsv(teacherId),
    };
    return CsvDownload(
      filename: csvFileName(kind, _nowFn()),
      content: buildCsvContent(csvHeaders(_l10n, kind), rows),
      rowCount: rows.length,
    );
  }

  Future<List<List<Object?>>> _buildStudentsCsv(String teacherId) async {
    final studentsSpec =
        backupTables.firstWhere((spec) => spec.key == 'students');
    final groupsSpec =
        backupTables.firstWhere((spec) => spec.key == 'groups');
    final enrollmentsSpec =
        backupTables.firstWhere((spec) => spec.key == 'enrollments');
    final students = (await _fetchTable(studentsSpec, teacherId: teacherId))
        .map(Student.fromJson)
        .toList();
    final groups = (await _fetchTable(groupsSpec, teacherId: teacherId))
        .map(Group.fromJson)
        .toList();
    final enrollments =
        (await _fetchTable(enrollmentsSpec, teacherId: teacherId))
            .map(Enrollment.fromJson)
            .toList();
    return studentsCsvRows(
      l10n: _l10n,
      students: students,
      groups: groups,
      enrollments: enrollments,
    );
  }

  Future<List<List<Object?>>> _buildInvoicesCsv(String teacherId) async {
    final invoicesSpec =
        backupTables.firstWhere((spec) => spec.key == 'invoices');
    final invoices =
        await _fetchTable(invoicesSpec, teacherId: teacherId);
    // `invoice_balances` view — بلا `created_at` فالتصفح بمعرّف الفاتورة.
    final balances = await _fetchPaged(
      'invoice_balances',
      columns: const ['invoice_id', 'total', 'paid', 'balance'],
      orderColumn: 'invoice_id',
      teacherId: teacherId,
    );
    final students = await _fetchPaged(
      'students',
      columns: const ['id', 'name', 'public_code'],
      orderColumn: 'created_at',
      teacherId: teacherId,
    );
    final groups = await _fetchPaged(
      'groups',
      columns: const ['id', 'name'],
      orderColumn: 'created_at',
      teacherId: teacherId,
    );
    return invoicesCsvRows(
      invoices: invoices,
      balancesByInvoiceId: {
        for (final b in balances) b['invoice_id'] as String: b,
      },
      studentNames: {
        for (final s in students) s['id'] as String: s['name'] as String,
      },
      studentCodes: {
        for (final s in students)
          s['id'] as String: s['public_code'] as String,
      },
      groupNames: {
        for (final g in groups) g['id'] as String: g['name'] as String,
      },
    );
  }

  Future<List<List<Object?>>> _buildPaymentsCsv(String teacherId) async {
    final paymentsSpec =
        backupTables.firstWhere((spec) => spec.key == 'payments');
    final payments =
        await _fetchTable(paymentsSpec, teacherId: teacherId);
    final invoices = await _fetchPaged(
      'invoices',
      columns: const ['id', 'period_month', 'student_id'],
      orderColumn: 'created_at',
      teacherId: teacherId,
    );
    final students = await _fetchPaged(
      'students',
      columns: const ['id', 'name'],
      orderColumn: 'created_at',
      teacherId: teacherId,
    );
    final studentNames = {
      for (final s in students) s['id'] as String: s['name'] as String,
    };
    return paymentsCsvRows(
      l10n: _l10n,
      payments: payments,
      invoicesById: {
        for (final inv in invoices)
          inv['id'] as String: (
            period: inv['period_month'] as String? ?? '',
            student: studentNames[inv['student_id'] as String? ?? ''] ?? '—',
          ),
      },
    );
  }

  Future<List<List<Object?>>> _buildAttendanceCsv(String teacherId) async {
    final attendanceSpec =
        backupTables.firstWhere((spec) => spec.key == 'attendance');
    final rows = await _fetchTable(attendanceSpec, teacherId: teacherId);
    final sessions = await _fetchPaged(
      'sessions',
      columns: const ['id', 'session_date', 'group_id'],
      orderColumn: 'created_at',
      teacherId: teacherId,
    );
    final groups = await _fetchPaged(
      'groups',
      columns: const ['id', 'name'],
      orderColumn: 'created_at',
      teacherId: teacherId,
    );
    final students = await _fetchPaged(
      'students',
      columns: const ['id', 'name'],
      orderColumn: 'created_at',
      teacherId: teacherId,
    );
    return attendanceCsvRows(
      l10n: _l10n,
      rows: rows,
      sessionsById: {
        for (final s in sessions)
          s['id'] as String: (
            date: s['session_date'] as String? ?? '',
            groupId: s['group_id'] as String? ?? '',
          ),
      },
      groupNames: {
        for (final g in groups) g['id'] as String: g['name'] as String,
      },
      studentNames: {
        for (final s in students) s['id'] as String: s['name'] as String,
      },
    );
  }

  Future<List<List<Object?>>> _buildScoresCsv(String teacherId) async {
    final scoresSpec =
        backupTables.firstWhere((spec) => spec.key == 'scores');
    final assessmentsSpec =
        backupTables.firstWhere((spec) => spec.key == 'assessments');
    final studentsSpec =
        backupTables.firstWhere((spec) => spec.key == 'students');
    final groupsSpec =
        backupTables.firstWhere((spec) => spec.key == 'groups');
    final scores = (await _fetchTable(scoresSpec, teacherId: teacherId))
        .map(Score.fromJson)
        .toList();
    final assessments =
        (await _fetchTable(assessmentsSpec, teacherId: teacherId))
            .map(Assessment.fromJson)
            .toList();
    final students = (await _fetchTable(studentsSpec, teacherId: teacherId))
        .map(Student.fromJson)
        .toList();
    final groups = (await _fetchTable(groupsSpec, teacherId: teacherId))
        .map(Group.fromJson)
        .toList();
    return scoresCsvRows(
      scores: scores,
      assessments: assessments,
      students: students,
      groups: groups,
    );
  }

  Future<List<List<Object?>>> _buildExpensesCsv(String teacherId) async {
    final expensesSpec =
        backupTables.firstWhere((spec) => spec.key == 'expenses');
    final expenses =
        await _fetchTable(expensesSpec, teacherId: teacherId);
    return expensesCsvRows(expenses: expenses);
  }

  @override
  Future<DateTime?> lastExportAt(String teacherId) async {
    final rows = await _service.select(
      'teacher_settings',
      columns: 'last_export_at',
      filters: {'teacher_id': teacherId},
    );
    final raw = _firstRow(rows)?['last_export_at'];
    if (raw is! String) return null;
    return DateTime.tryParse(raw);
  }

  @override
  Future<bool> isOwner(String teacherId) async {
    final uid = _service.currentUserId;
    if (uid == null) return false;
    final owned = await _service.select(
      'teachers',
      columns: 'id',
      filters: {'id': teacherId, 'owner_user_id': uid},
    );
    if (owned.isNotEmpty) return true;
    final memberships = await _service.select(
      'teacher_members',
      columns: 'role',
      filters: {'teacher_id': teacherId, 'user_id': uid, 'status': 'active'},
    );
    return memberships.any((m) => m['role'] == 'owner');
  }

  @override
  Future<void> touchLastExportAt(String teacherId) async {
    await _service.upsertRow(
      'teacher_settings',
      {
        'teacher_id': teacherId,
        'last_export_at': _nowFn().toUtc().toIso8601String(),
      },
      onConflict: 'teacher_id',
    );
  }

  @override
  Future<BackupImportReport> importJson(
    String teacherId,
    String jsonText,
  ) async {
    final validation = parseBackupJson(jsonText);
    if (!validation.ok) {
      throw AppError(
        kind: AppErrorKind.validation,
        arbKey: validation.errors.first.arbKey,
      );
    }
    final data = (jsonDecode(jsonText) as Map<String, dynamic>)['data']
        as Map<String, dynamic>;
    // بداية الاستيراد — تُميّز التنبيهات التي يولّدها تريجر الوصول
    // أثناء هذا الاستيراد نفسه عن تنبيهات النسخة الأصلية.
    final importStartedAt = _nowFn().toUtc().toIso8601String();
    final tables = <TableImportResult>[];
    var totalImported = 0;
    var totalSkipped = 0;
    var totalFailed = 0;
    var settingsUpdated = false;
    final errorSamples = <BackupImportError>[];

    void noteError(String tableKey, Object error) {
      if (errorSamples.length >= 5) return;
      errorSamples.add(
        BackupImportError(
          tableKey: tableKey,
          errorKey: error is AppError
              ? error.arbKey
              : 'common_unexpected_error',
        ),
      );
    }

    // إعدادات المدرس أولًا (دمج محقّق في صف الحساب الحالي) — فشله
    // يُسجَّل ويبقى `settingsUpdated=false` وتستمر الجداول.
    final rawSettings = data['teacher_settings'];
    if (rawSettings is Map<String, dynamic>) {
      try {
        final current = await _fetchSettingsRow(teacherId);
        final merged = mergeSettingsForImport(
          fileSettings: rawSettings,
          currentSettings: current,
          teacherId: teacherId,
        );
        if (merged.errorKey != null) {
          noteError(
            backupSettingsTableKey,
            AppError(
              kind: AppErrorKind.validation,
              arbKey: merged.errorKey!,
            ),
          );
        } else if (merged.input != null) {
          await _service.upsertRow(
            'teacher_settings',
            settingsUpsertRow(teacherId, merged.input!),
            onConflict: 'teacher_id',
          );
          settingsUpdated = true;
        }
      } catch (e) {
        noteError(backupSettingsTableKey, e);
      }
    }

    // المراجع المؤجلة للمرور الثاني: ذاتية (sessions/payments) أو
    // عابرة لجدول لاحق (scores.exam_attempt_id ← exam_attempts).
    final deferred = <_DeferredRef>[];
    for (final spec in backupTables) {
      final raw = data[spec.key];
      final list = <Map<String, dynamic>>[];
      if (raw is List) {
        for (final row in raw) {
          list.add(row as Map<String, dynamic>);
        }
      }
      var imported = 0;
      var skipped = 0;
      var failed = 0;
      if (list.isNotEmpty) {
        // هويات الصفوف الموجودة حاليًا في نطاق هذا المدرس — مُصفّحة.
        final existingRows =
            await _fetchTable(spec, teacherId: teacherId, columns: spec.pk);
        final existing =
            existingRows.map((row) => pkKeyOf(spec, row)).toSet();

        // تنبيهات الوصول/المغادرة: إدراج الحضور في هذا الاستيراد
        // نفسه يُطلق تريجرًا ينشئ تنبيهات تلقائية بنفس القيد الفريد —
        // فقبل إدراج صفوف النسخة تُحذف المولَّدة أثناء هذا الاستيراد
        // فقط (`created_at >=` بدايته) لجلسات النسخة.
        if (spec.key == 'guardian_notifications') {
          final sessionIds = list
              .map((row) => row['session_id'])
              .whereType<String>()
              .where((id) => id.isNotEmpty)
              .toSet()
              .toList();
          if (sessionIds.isNotEmpty) {
            try {
              await _service.deleteRange(
                'guardian_notifications',
                filters: {'teacher_id': teacherId},
                inColumn: 'session_id',
                inValues: sessionIds,
                rangeColumn: 'created_at',
                rangeFrom: importStartedAt,
              );
            } catch (e) {
              noteError(spec.key, e);
            }
          }
        }

        // الدفعات: الأصليات أولًا ثم العكسيات — تريجر 0089 يرفض
        // الدفعة السالبة بلا رابط أصلي صالح.
        final orderedList = spec.key == 'payments'
            ? orderPaymentsForRestore(list)
            : list;
        for (final row in orderedList) {
          final key = pkKeyOf(spec, row);
          if (existing.contains(key)) {
            skipped++;
            continue;
          }
          final payload = toInsertRow(spec, row, teacherId);
          if (spec.key == 'sessions') {
            final origin = payload['origin_session_id'];
            if (origin is String && origin.isNotEmpty) {
              deferred.add(
                _DeferredRef(
                  table: 'sessions',
                  targetTable: 'sessions',
                  match: {'id': payload['id']?.toString() ?? ''},
                  field: 'origin_session_id',
                  value: origin,
                ),
              );
              payload['origin_session_id'] = null;
            }
          }
          if (spec.key == 'payments') {
            final rev = payload['reverses_payment_id'];
            if (rev is String && rev.isNotEmpty) {
              // الأصلية موجودة فعلًا لحظة الإدراج (في القاعدة أصلًا
              // أو أُدرجت قبل العكسية — `existing` تُحدَّث حيًا):
              // الرابط يبقى في صف الإدراج؛ وإلا يُؤجَّل.
              if (!existing.contains(rev)) {
                deferred.add(
                  _DeferredRef(
                    table: 'payments',
                    targetTable: 'payments',
                    match: {'id': payload['id']?.toString() ?? ''},
                    field: 'reverses_payment_id',
                    value: rev,
                  ),
                );
                payload['reverses_payment_id'] = null;
              }
            }
          }
          if (spec.key == 'scores') {
            final attemptId = payload['exam_attempt_id'];
            if (attemptId is String && attemptId.isNotEmpty) {
              deferred.add(
                _DeferredRef(
                  table: 'scores',
                  targetTable: 'exam_attempts',
                  match: {
                    'assessment_id':
                        payload['assessment_id']?.toString() ?? '',
                    'student_id': payload['student_id']?.toString() ?? '',
                  },
                  field: 'exam_attempt_id',
                  value: attemptId,
                ),
              );
              payload['exam_attempt_id'] = null;
            }
          }
          try {
            await _service.insertRow(spec.key, payload);
          } catch (e) {
            failed++;
            noteError(spec.key, e);
            continue;
          }
          existing.add(key);
          imported++;
        }
      }
      tables.add(
        TableImportResult(
          key: spec.key,
          imported: imported,
          skipped: skipped,
          failed: failed,
        ),
      );
      totalImported += imported;
      totalSkipped += skipped;
      totalFailed += failed;
    }

    // المرور الثاني: إصلاح المراجع المؤجلة إن وُجد طرفاها الآن —
    // المطابقة بكل أعمدة `match` معًا، وفقط عندما الحقل الحالي فارغ.
    for (final d in deferred) {
      final target = await _service.select(
        d.targetTable,
        columns: 'id',
        filters: {'teacher_id': teacherId, 'id': d.value},
      );
      if (target.isEmpty) continue;
      final current = await _service.selectUnordered(
        d.table,
        columns: d.field,
        filters: {'teacher_id': teacherId, ...d.match},
      );
      final currentRow = _firstRow(current);
      if (currentRow == null) continue;
      if (currentRow[d.field] != null) continue;
      try {
        await _service.updateRow(
          d.table,
          {d.field: d.value},
          filters: {'teacher_id': teacherId, ...d.match},
        );
      } catch (e) {
        noteError(d.table, e);
      }
    }

    return BackupImportReport(
      tables: tables,
      totalImported: totalImported,
      totalSkipped: totalSkipped,
      totalFailed: totalFailed,
      settingsUpdated: settingsUpdated,
      errorSamples: errorSamples,
    );
  }
}

/// مرجع مؤجَّل للمرور الثاني في الاستيراد — `deferred` في الويب.
class _DeferredRef {
  const _DeferredRef({
    required this.table,
    required this.targetTable,
    required this.match,
    required this.field,
    required this.value,
  });

  /// الجدول الذي يحمل الصف المستورَد (مصدر الخطأ عند فشل الإصلاح).
  final String table;

  /// الجدول الذي يجب أن يوجد فيه الصف المستهدَف بالقيمة.
  final String targetTable;

  /// أعمدة مطابقة الصف المستورَد (معرّفه أو مفتاحه المركّب).
  final Map<String, Object> match;

  /// الحقل المؤجَّل.
  final String field;

  /// القيمة المطلوبة.
  final String value;
}
