import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/backup/data/backup_repository_impl.dart';
import 'package:mister/features/backup/domain/models/backup.dart';
import 'package:mister/l10n/app_localizations_ar.dart';

import 'data_layer_test.dart' show FakeSupabaseService;

// F3-T3 — اختبارات `BackupRepositoryImpl` فوق Fake يثبّت الكتابات
// (ذهاب وإياب حي + تخطّي الموجود + فرض teacher_id + دمج الإعدادات +
// المراجع المؤجلة + تنظيف التنبيهات + ترتيب الدفعات + CSV الستة +
// isOwner + last_export_at) — عقود v3.2 §9-2.

/// Fake يثبّت الكتابات في `tables` كما تفعل القاعدة الحقيقية —
/// الأصل يسجّل فقط؛ والاستمرارية هنا لازمة لاختبار إعادة الاستيراد
/// والمرور الثاني للمراجع المؤجلة.
class _PersistingFake extends FakeSupabaseService {
  @override
  Future<Map<String, dynamic>> insertRow(
    String table,
    Map<String, dynamic> values,
  ) async {
    final row = await super.insertRow(table, values);
    (tables[table] ??= <Map<String, dynamic>>[])
        .add(Map<String, dynamic>.from(values));
    return row;
  }

  @override
  Future<void> upsertRow(
    String table,
    Map<String, dynamic> values, {
    required String onConflict,
  }) async {
    await super.upsertRow(table, values, onConflict: onConflict);
    final rows = tables[table] ??= <Map<String, dynamic>>[];
    final conflict = values[onConflict];
    final idx = rows.indexWhere((r) => r[onConflict] == conflict);
    if (idx >= 0) {
      rows[idx] = {...rows[idx], ...values};
    } else {
      rows.add(Map<String, dynamic>.from(values));
    }
  }

  @override
  Future<Map<String, dynamic>> updateRow(
    String table,
    Map<String, dynamic> values, {
    required Map<String, Object> filters,
  }) async {
    final row = await super.updateRow(table, values, filters: filters);
    for (final existing in tables[table] ?? const <Map<String, dynamic>>[]) {
      if (filters.entries.every((e) => existing[e.key] == e.value)) {
        existing.addAll(values);
      }
    }
    return row;
  }
}

/// Fake يفشل إدراج جداول محددة — لفحص عدّ الفشل وعيّنات ≤ 5.
class _FailingFake extends _PersistingFake {
  _FailingFake(this.failTables);

  final Set<String> failTables;

  @override
  Future<Map<String, dynamic>> insertRow(
    String table,
    Map<String, dynamic> values,
  ) async {
    if (failTables.contains(table)) throw Exception('boom');
    return super.insertRow(table, values);
  }
}

void main() {
  const teacherId = 't1';
  final fixedNow = DateTime.utc(2026, 11, 30, 12);

  BackupRepositoryImpl repo(_PersistingFake fake) => BackupRepositoryImpl(
        fake,
        AppLocalizationsAr(),
        nowFn: () => fixedNow,
      );

  void seedSource(_PersistingFake fake) {
    fake.tables['teacher_settings'] = [
      {
        'teacher_id': teacherId,
        'whatsapp_template': 'تذكير {name}',
        'center_share_percent': 10,
        'reminder_minutes': 15,
        'theme': 'dark',
        'brand_name': 'مركزي',
        'brand_logo_path': '$teacherId/logo.png',
        'brand_accent': '#112233',
        'push_daily_digest_enabled': true,
        'push_daily_digest_time': '07:30',
        'last_export_at': '2026-11-01T00:00:00.000Z',
        'created_at': '2026-01-01T00:00:00Z',
        'updated_at': '2026-11-01T00:00:00Z',
      },
    ];
    fake.tables['students'] = [
      {
        'id': 's1',
        'teacher_id': teacherId,
        'public_code': 'ST-1',
        'name': 'أحمد',
        'created_at': '2026-01-05T00:00:00Z',
        'updated_at': '2026-01-05T00:00:00Z',
      },
      {
        'id': 's2',
        'teacher_id': teacherId,
        'public_code': 'ST-2',
        'name': 'سارة',
        'paused': true,
        'created_at': '2026-01-06T00:00:00Z',
        'updated_at': '2026-01-06T00:00:00Z',
      },
    ];
    fake.tables['groups'] = [
      {
        'id': 'g1',
        'teacher_id': teacherId,
        'name': 'فيزياء السبت',
        'billing_type': 'monthly_fixed',
        'price': 400,
        'days': [6],
        'start_time': '16:00:00',
        'duration_minutes': 90,
        'created_at': '2026-01-05T00:00:00Z',
        'updated_at': '2026-01-05T00:00:00Z',
      },
    ];
    fake.tables['enrollments'] = [
      {
        'id': 'e1',
        'teacher_id': teacherId,
        'student_id': 's1',
        'group_id': 'g1',
        'created_at': '2026-01-05T00:00:00Z',
      },
    ];
    fake.tables['guardians'] = [
      {
        'id': 'gu1',
        'teacher_id': teacherId,
        'user_id': 'u-other',
        'name': 'أب أحمد',
        'created_at': '2026-01-05T00:00:00Z',
      },
    ];
    fake.tables['sessions'] = [
      {
        'id': 'se1',
        'teacher_id': teacherId,
        'group_id': 'g1',
        'session_date': '2026-11-28',
        'created_at': '2026-11-28T00:00:00Z',
      },
      {
        'id': 'se2',
        'teacher_id': teacherId,
        'group_id': 'g1',
        'session_date': '2026-11-29',
        'origin_session_id': 'se1',
        'created_at': '2026-11-29T00:00:00Z',
      },
    ];
    fake.tables['invoices'] = [
      {
        'id': 'i1',
        'teacher_id': teacherId,
        'student_id': 's1',
        'group_id': 'g1',
        'period_month': '2026-11',
        'created_at': '2026-11-01T00:00:00Z',
      },
    ];
    fake.tables['invoice_balances'] = [
      {
        'invoice_id': 'i1',
        'teacher_id': teacherId,
        'total': 400,
        'paid': 250,
        'balance': 150,
      },
    ];
    // العكسية قبل الأصلية عمدًا — الترتيب واجب التنفيذ.
    fake.tables['payments'] = [
      {
        'id': 'p2',
        'teacher_id': teacherId,
        'invoice_id': 'i1',
        'amount': -250,
        'method': 'cash',
        'paid_on': '2026-11-11',
        'reverses_payment_id': 'p1',
        'created_at': '2026-11-11T00:00:00Z',
      },
      {
        'id': 'p1',
        'teacher_id': teacherId,
        'invoice_id': 'i1',
        'amount': 250,
        'method': 'cash',
        'paid_on': '2026-11-10',
        'created_at': '2026-11-10T00:00:00Z',
      },
    ];
    fake.tables['attendance'] = [
      {
        'id': 'at1',
        'teacher_id': teacherId,
        'session_id': 'se1',
        'student_id': 's1',
        'status': 'p',
        'created_at': '2026-11-28T00:00:00Z',
      },
      {
        'id': 'at2',
        'teacher_id': teacherId,
        'session_id': 'se1',
        'student_id': 's2',
        'status': 'a',
        'created_at': '2026-11-28T00:00:00Z',
      },
    ];
    fake.tables['assessments'] = [
      {
        'id': 'a1',
        'teacher_id': teacherId,
        'group_id': 'g1',
        'title': 'اختبار 1',
        'type': 'exam',
        'assess_date': '2026-11-20',
        'max_score': 10,
        'pass_score': 5,
        'created_at': '2026-11-20T00:00:00Z',
        'updated_at': '2026-11-20T00:00:00Z',
      },
    ];
    fake.tables['scores'] = [
      {
        'assessment_id': 'a1',
        'student_id': 's1',
        'teacher_id': teacherId,
        'score': 8,
        'source': 'manual',
        'exam_attempt_id': 'att1',
        'created_at': '2026-11-20T00:00:00Z',
        'updated_at': '2026-11-20T00:00:00Z',
      },
    ];
    fake.tables['exam_attempts'] = [
      {
        'id': 'att1',
        'teacher_id': teacherId,
        'assessment_id': 'a1',
        'student_id': 's1',
        'created_at': '2026-11-20T00:00:00Z',
      },
    ];
    fake.tables['expenses'] = [
      {
        'id': 'ex1',
        'teacher_id': teacherId,
        'expense_date': '2026-11-05',
        'kind': 'rent',
        'amount': 1000,
        'created_at': '2026-11-05T00:00:00Z',
      },
    ];
    fake.tables['guardian_notifications'] = [
      {
        'id': 'n-old',
        'teacher_id': teacherId,
        'student_id': 's1',
        'session_id': 'se1',
        'kind': 'attendance',
        'event_at': '2026-11-01T00:00:00Z',
        'created_at': '2026-11-01T00:00:00Z',
      },
    ];
  }

  group('exportJson', () {
    test('الملف: الصيغة + الإصدار + 28 جدولًا + العدّ + اسم الملف', () async {
      final fake = _PersistingFake();
      seedSource(fake);
      final download = await repo(fake).exportJson(teacherId);
      expect(download.filename, 'mister-backup-2026-11-30.json');
      expect(download.tableCount, 28);
      // 2 طلاب + 1 مجموعة + 1 تسجيل + 1 ولي + 2 حصة + 1 فاتورة +
      // 2 دفعة + 2 حضور + 1 تقييم + 1 درجة + 1 محاولة + 1 مصروف +
      // 1 تنبيه = 17 صفًا (بلا صف الإعدادات وبلا view الرصيد).
      expect(download.rowCount, 17);
      final file = jsonDecode(download.content) as Map<String, dynamic>;
      expect(file['format'], 'teacher-app-backup');
      expect(file['version'], 1);
      expect(file['teacher_id'], teacherId);
      final data = file['data'] as Map<String, dynamic>;
      expect(
        (data['teacher_settings'] as Map<String, dynamic>)['brand_name'],
        'مركزي',
      );
      expect((data['students'] as List).length, 2);
      expect((data['payments'] as List).length, 2);
      expect(data.keys.length, 29); // 28 جدولًا + الإعدادات
    });

    test('بلا صف إعدادات: teacher_settings null ويمرّ التحقق', () async {
      final fake = _PersistingFake();
      fake.tables['students'] = [
        {
          'id': 's1',
          'teacher_id': teacherId,
          'public_code': 'ST-1',
          'name': 'أحمد',
          'created_at': '2026-01-05T00:00:00Z',
          'updated_at': '2026-01-05T00:00:00Z',
        },
      ];
      final download = await repo(fake).exportJson(teacherId);
      final file = jsonDecode(download.content) as Map<String, dynamic>;
      expect((file['data'] as Map)['teacher_settings'], isNull);
    });
  });

  group('importJson — ذهاب وإياب', () {
    test('تصدير حي ثم استيراد في حساب فارغ: كل الصفوف + الإعدادات',
        () async {
      final source = _PersistingFake();
      seedSource(source);
      final exported = await repo(source).exportJson(teacherId);

      final target = _PersistingFake();
      final r = repo(target);
      final report = await r.importJson(teacherId, exported.content);

      expect(report.totalImported, 17);
      expect(report.totalSkipped, 0);
      expect(report.totalFailed, 0);
      expect(report.settingsUpdated, isTrue);
      expect(report.errorSamples, isEmpty);
      expect(report.tables.length, 28);
      expect(report.tables.firstWhere((t) => t.key == 'students').imported,
          2,);
      // teacher_id يُفرض على كل صف مستورَد.
      for (final insert in target.inserts) {
        expect(insert.values['teacher_id'], teacherId);
      }
      // guardians.user_id يُصفَّر دائمًا عند الاستيراد.
      final guardian = target.inserts.firstWhere(
        (i) => i.table == 'guardians',
      );
      expect(guardian.values['user_id'], isNull);
      // الإعدادات المدموجة وصلت (القالب + اللهجة)؛ ومسار الشعار
      // يبقى للحساب الهدف دائمًا — حساب فارغ فلا شعار (تصميم الويب).
      final settings = target.tables['teacher_settings']!.single;
      expect(settings['whatsapp_template'], 'تذكير {name}');
      expect(settings['theme'], 'dark');
      expect(settings['brand_logo_path'], isNull);
      // last_export_at لا يمسّه الاستيراد إطلاقًا.
      expect(settings['last_export_at'], isNull);
      expect(
        target.inserts
            .where((i) => i.table == 'teacher_settings')
            .any((i) => i.values.containsKey('last_export_at')),
        isFalse,
      );
    });

    test('إعادة الاستيراد نفسه: كل شيء يُتخطى — بلا إدراج مكرر', () async {
      final source = _PersistingFake();
      seedSource(source);
      final exported = await repo(source).exportJson(teacherId);

      final target = _PersistingFake();
      final r = repo(target);
      await r.importJson(teacherId, exported.content);
      // إدراجات الجداول فقط (بلا upsert الإعدادات المتكرر كل مرة).
      int dataInserts() => target.inserts
          .where((i) => i.table != 'teacher_settings')
          .length;
      final insertsAfterFirst = dataInserts();
      final second = await r.importJson(teacherId, exported.content);
      expect(second.totalImported, 0);
      expect(second.totalSkipped, 17);
      expect(second.totalFailed, 0);
      expect(dataInserts(), insertsAfterFirst);
    });

    test('صف موجود مسبقًا يُتخطى والباقي يُستورَد', () async {
      final source = _PersistingFake();
      seedSource(source);
      final exported = await repo(source).exportJson(teacherId);

      final target = _PersistingFake();
      target.tables['students'] = [
        {
          'id': 's1',
          'teacher_id': teacherId,
          'public_code': 'ST-1',
          'name': 'أحمد',
          'created_at': '2026-01-05T00:00:00Z',
          'updated_at': '2026-01-05T00:00:00Z',
        },
      ];
      final report = await repo(target).importJson(
        teacherId,
        exported.content,
      );
      expect(report.totalImported, 16);
      expect(report.totalSkipped, 1);
      expect(
        report.tables.firstWhere((t) => t.key == 'students').skipped,
        1,
      );
    });

    test('ملف فاسد/أجنبي/نسخة أحدث ← AppError بمفتاح التحقق', () async {
      final r = repo(_PersistingFake());
      await expectLater(
        () => r.importJson(teacherId, '{oops'),
        throwsA(isA<AppError>().having(
          (e) => e.arbKey,
          'arbKey',
          'settings_settings_api_backup_not_json',
        ),),
      );
      await expectLater(
        () => r.importJson(
          teacherId,
          jsonEncode({
            'format': 'other',
            'version': 1,
            'data': <String, dynamic>{},
          }),
        ),
        throwsA(isA<AppError>().having(
          (e) => e.arbKey,
          'arbKey',
          'settings_settings_api_backup_unknown_format',
        ),),
      );
      await expectLater(
        () => r.importJson(
          teacherId,
          jsonEncode({
            'format': 'teacher-app-backup',
            'version': 2,
            'data': <String, dynamic>{},
          }),
        ),
        throwsA(isA<AppError>().having(
          (e) => e.arbKey,
          'arbKey',
          'settings_settings_api_backup_version_too_new',
        ),),
      );
    });

    test('فشل إدراج 7 جداول: المجاميع صحيحة والعيّنات ≤ 5', () async {
      final source = _PersistingFake();
      seedSource(source);
      final exported = await repo(source).exportJson(teacherId);

      final failing = _FailingFake({
        'students',
        'groups',
        'sessions',
        'payments',
        'attendance',
        'scores',
        'expenses',
      });
      final report = await repo(failing).importJson(
        teacherId,
        exported.content,
      );
      // الصفوف الفاشلة: 2 + 1 + 2 + 2 + 2 + 1 + 1 = 11.
      expect(report.totalFailed, 11);
      expect(report.totalImported, 6); // 17 - 11
      expect(report.errorSamples.length, 5);
      for (final sample in report.errorSamples) {
        expect(sample.errorKey, 'common_unexpected_error');
      }
      // الجداول الناجحة ما زالت في التقرير بمجاميعها.
      expect(
        report.tables.firstWhere((t) => t.key == 'guardians').imported,
        1,
      );
    });
  });

  group('importJson — المراجع المؤجلة والترتيب والتنظيف', () {
    test('الدفعات: الأصلية تُدرج قبل العكسية رغم ترتيب الملف', () async {
      final source = _PersistingFake();
      seedSource(source);
      final exported = await repo(source).exportJson(teacherId);
      final target = _PersistingFake();
      await repo(target).importJson(teacherId, exported.content);
      final paymentInserts = target.inserts
          .where((i) => i.table == 'payments')
          .map((i) => i.values['id'] as String)
          .toList();
      expect(paymentInserts, ['p1', 'p2']);
      // العكسية احتفظت برابطها لأن الأصلية أُدرجت قبلها.
      final reversal = target.inserts.firstWhere(
        (i) => i.table == 'payments' && i.values['id'] == 'p2',
      );
      expect(reversal.values['reverses_payment_id'], 'p1');
      expect(
        target.updates.any((u) => u.table == 'payments'),
        isFalse,
      );
    });

    test('المرور الثاني: origin_session_id + exam_attempt_id يُصلحان',
        () async {
      final source = _PersistingFake();
      seedSource(source);
      final exported = await repo(source).exportJson(teacherId);
      final target = _PersistingFake();
      // الهدف se1 موجود أصلًا في الحساب الهدف (ليس في الملف كمكرر —
      // الملف يحمل se2 فقط كحصة جديدة برابط origin).
      final file = jsonDecode(exported.content) as Map<String, dynamic>;
      final data = file['data'] as Map<String, dynamic>;
      data['sessions'] = [
        {
          'id': 'se2',
          'teacher_id': 'other',
          'group_id': 'g1',
          'session_date': '2026-11-29',
          'origin_session_id': 'se1',
          'created_at': '2026-11-29T00:00:00Z',
        },
      ];
      target.tables['sessions'] = [
        {
          'id': 'se1',
          'teacher_id': teacherId,
          'group_id': 'g1',
          'session_date': '2026-11-28',
          'created_at': '2026-11-28T00:00:00Z',
        },
      ];
      final report = await repo(target).importJson(
        teacherId,
        jsonEncode(file),
      );
      // الملف بعد التعديل يحمل 16 صفًا (حصة واحدة فقط — se2).
      expect(report.totalImported, 16);
      // الإدراج بلا رابط (مؤجَّل) ثم الإصلاح في المرور الثاني.
      final sessionInsert = target.inserts.firstWhere(
        (i) => i.table == 'sessions',
      );
      expect(sessionInsert.values['origin_session_id'], isNull);
      final sessionFix = target.updates.firstWhere(
        (u) => u.table == 'sessions',
      );
      expect(sessionFix.values, <String, dynamic>{
        'origin_session_id': 'se1',
      });
      expect(
        target.tables['sessions']!
            .firstWhere((r) => r['id'] == 'se2')['origin_session_id'],
        'se1',
      );
      // الدرجة: exam_attempt_id أُصلح برابط att1 الموجود.
      final scoreFix = target.updates.firstWhere(
        (u) => u.table == 'scores',
      );
      expect(scoreFix.values, <String, dynamic>{
        'exam_attempt_id': 'att1',
      });
      expect(
        target.tables['scores']!.single['exam_attempt_id'],
        'att1',
      );
    });

    test('تنظيف التنبيهات: المولَّد أثناء الاستيراد يُحذف والقديم يبقى',
        () async {
      final source = _PersistingFake();
      seedSource(source);
      final exported = await repo(source).exportJson(teacherId);
      final target = _PersistingFake();
      target.tables['guardian_notifications'] = [
        {
          'id': 'n-old',
          'teacher_id': teacherId,
          'student_id': 's1',
          'session_id': 'se1',
          'kind': 'attendance',
          'event_at': '2026-11-01T00:00:00Z',
          'created_at': '2026-11-01T00:00:00Z',
        },
        {
          'id': 'n-trigger',
          'teacher_id': teacherId,
          'student_id': 's1',
          'session_id': 'se1',
          'kind': 'attendance',
          'event_at': '2026-11-30T12:30:00Z',
          'created_at': '2026-11-30T12:30:00.000Z',
        },
      ];
      final report = await repo(target).importJson(
        teacherId,
        exported.content,
      );
      // صف الملف n-old موجود أصلًا (فُحص قبل الحذف) فيُتخطى — 16
      // مستورَدًا من 17؛ والحذف أزال المولَّد n-trigger فقط.
      expect(report.totalImported, 16);
      expect(report.totalSkipped, 1);
      expect(target.deletes.length, 1);
      final call = target.deletes.single;
      expect(call.table, 'guardian_notifications');
      expect(call.inColumn, 'session_id');
      expect(call.inValues, contains('se1'));
      expect(call.rangeColumn, 'created_at');
      expect(call.rangeFrom, '2026-11-30T12:00:00.000Z');
      final ids = target.tables['guardian_notifications']!
          .map((r) => r['id'] as String)
          .toList();
      expect(ids, contains('n-old'));
      expect(ids, isNot(contains('n-trigger')));
    });
  });

  group('exportCsv — الأنواع الستة', () {
    test('الطلاب: BOM + ترويسات عربية + صفّان', () async {
      final fake = _PersistingFake();
      seedSource(fake);
      final csv = await repo(fake).exportCsv(teacherId, CsvKind.students);
      expect(csv.filename, 'students-2026-11-30.csv');
      expect(csv.content.startsWith('\uFEFF'), isTrue);
      expect(csv.rowCount, 2);
      expect(csv.content, contains('أحمد'));
      expect(csv.content, contains('سارة'));
    });

    test('الفواتير والمدفوعات والحضور والدرجات والمصروفات', () async {
      final fake = _PersistingFake();
      seedSource(fake);
      final r = repo(fake);
      final invoices = await r.exportCsv(teacherId, CsvKind.invoices);
      expect(invoices.rowCount, 1);
      expect(invoices.content, contains('2026-11'));
      expect(invoices.content, contains('150')); // المتبقي من الـview
      final payments = await r.exportCsv(teacherId, CsvKind.payments);
      expect(payments.rowCount, 2);
      expect(payments.content, contains('كاش'));
      final attendance = await r.exportCsv(teacherId, CsvKind.attendance);
      expect(attendance.rowCount, 2);
      expect(attendance.content, contains('حاضر'));
      expect(attendance.content, contains('غائب'));
      final scores = await r.exportCsv(teacherId, CsvKind.scores);
      expect(scores.rowCount, 1);
      expect(scores.content, contains('80')); // 8/10 = 80%
      final expenses = await r.exportCsv(teacherId, CsvKind.expenses);
      expect(expenses.rowCount, 1);
      expect(expenses.content, contains('1000'));
    });
  });

  group('isOwner + lastExportAt + touchLastExportAt', () {
    test('isOwner: مالك عبر teachers أو عضوية owner نشطة', () async {
      final fake = _PersistingFake();
      final r = repo(fake);
      fake.tables['teachers'] = [
        {'id': teacherId, 'owner_user_id': 'user-1'},
      ];
      expect(await r.isOwner(teacherId), isTrue);
      expect(await r.isOwner('other-teacher'), isFalse);

      fake.tables['teachers'] = [];
      fake.tables['teacher_members'] = [
        {
          'teacher_id': 'other-teacher',
          'user_id': 'user-1',
          'role': 'owner',
          'status': 'active',
        },
        {
          'teacher_id': 'third',
          'user_id': 'user-1',
          'role': 'assistant',
          'status': 'active',
        },
      ];
      expect(await r.isOwner('other-teacher'), isTrue);
      expect(await r.isOwner('third'), isFalse);
    });

    test('lastExportAt يقرأ القيمة أو null — واللمس يكتبها', () async {
      final fake = _PersistingFake();
      seedSource(fake);
      final r = repo(fake);
      expect(
        await r.lastExportAt(teacherId),
        DateTime.parse('2026-11-01T00:00:00.000Z'),
      );
      expect(await r.lastExportAt('no-such-teacher'), isNull);

      await r.touchLastExportAt(teacherId);
      expect(
        fake.tables['teacher_settings']!.single['last_export_at'],
        '2026-11-30T12:00:00.000Z',
      );
      expect(await r.lastExportAt(teacherId), fixedNow.toUtc());
    });
  });
}
