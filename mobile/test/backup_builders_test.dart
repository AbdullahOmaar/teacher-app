import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mister/features/backup/domain/backup_builders.dart';
import 'package:mister/features/backup/domain/models/backup.dart';
import 'package:mister/features/backup/domain/models/backup_import.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart';
import 'package:mister/l10n/app_localizations_ar.dart';
import 'package:mister/l10n/app_localizations_en.dart';

// F3-T3 — اختبارات الدوال النقية في `backup_builders.dart`
// (تحقق الملف + مفاتيح الصفوف + صفوف الإدراج + ترتيب الدفعات +
// دمج الإعدادات + صفوف CSV + ترجمة أخطاء التحقق) — عقود v3.2 §9-2.

void main() {
  group('parseBackupJson — التحقق الكامل قبل أي كتابة', () {
    String validFile({
      Map<String, dynamic>? settings,
      Map<String, dynamic>? tables,
      int version = 1,
    }) {
      final data = <String, dynamic>{
        for (final spec in backupTables) spec.key: <Object?>[],
        ...?tables,
      };
      if (settings != null) data['teacher_settings'] = settings;
      return jsonEncode({
        'format': backupFormat,
        'version': version,
        'exported_at': '2026-11-30T00:00:00.000Z',
        'teacher_id': 't1',
        'data': data,
      });
    }

    test('ليس JSON ← not_json', () {
      final v = parseBackupJson('{oops');
      expect(v.ok, isFalse);
      expect(v.errors.single.arbKey,
          'settings_settings_api_backup_not_json',);
    });

    test('الجذر مصفوفة ← bad_structure', () {
      final v = parseBackupJson('[]');
      expect(v.ok, isFalse);
      expect(v.errors.single.arbKey,
          'settings_settings_api_backup_bad_structure',);
    });

    test('صيغة التطبيق القديم (state/extras) ← legacy_format', () {
      final v = parseBackupJson(jsonEncode({
        'format': backupFormat,
        'version': 1,
        'state': <String, dynamic>{},
        'data': <String, dynamic>{},
      }),);
      expect(v.ok, isFalse);
      expect(v.errors.single.arbKey,
          'settings_settings_api_backup_legacy_format',);
    });

    test('صيغة غريبة ← unknown_format', () {
      final v = parseBackupJson(jsonEncode({
        'format': 'other-app-backup',
        'version': 1,
        'data': <String, dynamic>{},
      }),);
      expect(v.errors.single.arbKey,
          'settings_settings_api_backup_unknown_format',);
    });

    test('الإصدار مفقود/كسري/نصي ← version_missing', () {
      for (final bad in [0, 1.5, '1']) {
        final v = parseBackupJson(jsonEncode({
          'format': backupFormat,
          'version': bad,
          'data': <String, dynamic>{},
        }),);
        expect(v.errors.single.arbKey,
            'settings_settings_api_backup_version_missing',
            reason: 'version=$bad',);
      }
    });

    test('الإصدار 2 ← version_too_new (version=2, supported=1)', () {
      final v = parseBackupJson(validFile(version: 2));
      expect(v.ok, isFalse);
      expect(v.errors.single.arbKey,
          'settings_settings_api_backup_version_too_new',);
      expect(v.errors.single.version, 2);
      expect(v.errors.single.supported, 1);
    });

    test('الإصدار 1.0 مقبول كما في `Number.isInteger`', () {
      final v = parseBackupJson(validFile().replaceFirst(
        '"version":1',
        '"version":1.0',
      ),);
      expect(v.errors, isNotEmpty); // فارغ بلا إعدادات — لكن ليس خطأ إصدار
      expect(
        v.errors.any((e) =>
            e.arbKey == 'settings_settings_api_backup_version_missing',),
        isFalse,
      );
    });

    test('قسم data مفقود ← data_missing', () {
      final v = parseBackupJson(jsonEncode({
        'format': backupFormat,
        'version': 1,
      }),);
      expect(v.errors.single.arbKey,
          'settings_settings_api_backup_data_missing',);
    });

    test('قسم ليس قائمة ← section_not_list مع مفتاح الجدول', () {
      final v = parseBackupJson(validFile(
        tables: {'students': <String, dynamic>{'id': 's1'}},
      ),);
      // ملف فيه صف طالب واحد صحيح ليتجاوز فحص «فارغ».
      final withRow = parseBackupJson(validFile(
        tables: {
          'students': <String, dynamic>{'id': 's1'},
          'groups': [
            {'id': 'g1', 'teacher_id': 't1'},
          ],
        },
      ),);
      expect(withRow.errors.single.arbKey,
          'settings_settings_api_backup_section_not_list',);
      expect(withRow.errors.single.tableKey, 'students');
      expect(v.ok, isFalse);
    });

    test('صف ليس كائنًا ← section_bad_rows مع مفتاح الجدول', () {
      final v = parseBackupJson(validFile(
        tables: {
          'students': [
            {'id': 's1', 'teacher_id': 't1'},
            'not-a-row',
          ],
        },
      ),);
      expect(v.errors.single.arbKey,
          'settings_settings_api_backup_section_bad_rows',);
      expect(v.errors.single.tableKey, 'students');
    });

    test('قسم teacher_settings ليس كائنًا ← settings_invalid', () {
      final data = <String, dynamic>{
        for (final spec in backupTables) spec.key: <Object?>[],
        'teacher_settings': 'x',
      };
      final v = parseBackupJson(jsonEncode({
        'format': backupFormat,
        'version': 1,
        'data': data,
      }),);
      expect(
        v.errors.any((e) =>
            e.arbKey == 'settings_settings_api_backup_settings_invalid',),
        isTrue,
      );
    });

    test('أخطاء الأقسام تتراكم (بلا توقف عند أول خطأ)', () {
      final v = parseBackupJson(validFile(
        tables: {
          'students': 'x',
          'groups': [42],
        },
      ),);
      expect(v.errors.length, 2);
      expect(
        v.errors.map((e) => e.tableKey).toSet(),
        {'students', 'groups'},
      );
    });

    test('فارغ تمامًا (صفر صفوف بلا إعدادات) ← empty', () {
      final v = parseBackupJson(validFile());
      expect(v.errors.single.arbKey, 'settings_settings_api_backup_empty');
    });

    test('ملف صالح: ok + عدّادات + hasSettings + معرّف المصدر', () {
      final v = parseBackupJson(validFile(
        settings: {'teacher_id': 't1', 'theme': 'dark'},
        tables: {
          'students': [
            {'id': 's1', 'teacher_id': 't1'},
            {'id': 's2', 'teacher_id': 't1'},
          ],
          'groups': [
            {'id': 'g1', 'teacher_id': 't1'},
          ],
        },
      ),);
      expect(v.ok, isTrue);
      expect(v.version, 1);
      expect(v.sourceTeacherId, 't1');
      expect(v.hasSettings, isTrue);
      expect(v.counts['students'], 2);
      expect(v.counts['groups'], 1);
      expect(v.counts['payments'], 0);
      expect(v.counts.length, 28);
    });

    test('الإعدادات وحدها كافية (بلا صفوف) — ليست empty', () {
      final v = parseBackupJson(validFile(
        settings: {'teacher_id': 't1'},
      ),);
      expect(v.ok, isTrue);
      expect(v.hasSettings, isTrue);
    });
  });

  group('pkKeyOf + toInsertRow', () {
    BackupTableSpec spec(String key) =>
        backupTables.firstWhere((s) => s.key == key);

    test('pk أحادي ومركّب والغائب = فراغ', () {
      expect(pkKeyOf(spec('students'), {'id': 's1'}), 's1');
      expect(
        pkKeyOf(spec('scores'), {
          'assessment_id': 'a1',
          'student_id': 's1',
        }),
        'a1|s1',
      );
      expect(pkKeyOf(spec('students'), {}), '');
      expect(
        pkKeyOf(spec('receipt_counters'), {'counter_year': 2026}),
        '2026',
      );
    });

    test('القائمة البيضاء تُسقط الأعمدة الأجنبية + teacher_id يُفرض', () {
      final row = toInsertRow(
        spec('students'),
        {
          'id': 's1',
          'teacher_id': 'other',
          'name': 'أحمد',
          'secret_column': 'x',
        },
        't1',
      );
      expect(row['teacher_id'], 't1');
      expect(row['name'], 'أحمد');
      expect(row.containsKey('secret_column'), isFalse);
    });

    test('قواعد إعادة الربط الست', () {
      // guardians.user_id يُصفَّر دائمًا.
      expect(
        toInsertRow(
          spec('guardians'),
          {'id': 'g1', 'user_id': 'u9', 'name': 'أب'},
          't1',
        )['user_id'],
        isNull,
      );
      // daily_closings.closed_by = المستورِد دائمًا.
      expect(
        toInsertRow(
          spec('daily_closings'),
          {'id': 'd1', 'closed_by': 'u9'},
          't1',
        )['closed_by'],
        't1',
      );
      // payment_proofs.reviewed_by يُفرض فقط إن كان مضبوطًا.
      expect(
        toInsertRow(
          spec('payment_proofs'),
          {'id': 'p1', 'reviewed_by': 'u9'},
          't1',
        )['reviewed_by'],
        't1',
      );
      expect(
        toInsertRow(spec('payment_proofs'), {'id': 'p1'}, 't1')
            .containsKey('reviewed_by'),
        isFalse,
      );
      // activity_log: actor_id + actor_role.
      final act = toInsertRow(
        spec('activity_log'),
        {'id': 'a1', 'actor_id': 'u9', 'actor_role': 'assistant'},
        't1',
      );
      expect(act['actor_id'], 't1');
      expect(act['actor_role'], 'owner');
      // push_subscriptions: user_id للمشترك teacher فقط.
      expect(
        toInsertRow(
          spec('push_subscriptions'),
          {'id': 'ps1', 'subscriber_kind': 'teacher', 'user_id': 'u9'},
          't1',
        )['user_id'],
        't1',
      );
      expect(
        toInsertRow(
          spec('push_subscriptions'),
          {'id': 'ps1', 'subscriber_kind': 'guardian', 'user_id': 'u9'},
          't1',
        )['user_id'],
        'u9',
      );
      // at_risk_followups.followed_by = المستورِد.
      expect(
        toInsertRow(
          spec('at_risk_followups'),
          {'id': 'f1', 'followed_by': 'u9'},
          't1',
        )['followed_by'],
        't1',
      );
    });
  });

  group('orderPaymentsForRestore', () {
    test('العكسيات آخرًا بترتيب مستقر — بلا تعديل للقائمة الأصلية', () {
      final rows = [
        {'id': 'p1', 'reverses_payment_id': 'p0'},
        {'id': 'p2'},
        {'id': 'p3', 'reverses_payment_id': 'p2'},
        {'id': 'p4'},
      ];
      final ordered = orderPaymentsForRestore(rows);
      expect(ordered.map((r) => r['id']).toList(), ['p2', 'p4', 'p1', 'p3']);
      expect(rows.map((r) => r['id']).toList(), ['p1', 'p2', 'p3', 'p4']);
      expect(identical(ordered, rows), isFalse);
    });
  });

  group('mergeSettingsForImport', () {
    const teacherId = 't1';

    test('بلا إعدادات في الملف ← (null, null) — لا شيء يُدمج', () {
      final r = mergeSettingsForImport(
        fileSettings: null,
        currentSettings: {'teacher_id': teacherId, 'theme': 'dark'},
        teacherId: teacherId,
      );
      expect(r.input, isNull);
      expect(r.errorKey, isNull);
    });

    test('ملف كامل بلا حالي ← قيم الملف + افتراضيات الويب', () {
      final r = mergeSettingsForImport(
        fileSettings: {
          'whatsapp_template': 'تذكير: {name}',
          'center_share_percent': 20,
          'reminder_minutes': 30,
          'theme': 'dark',
          'brand_name': 'مركزي',
          'brand_accent': '#1A2B3C',
          'push_daily_digest_enabled': false,
          'push_daily_digest_time': '08:00',
        },
        currentSettings: null,
        teacherId: teacherId,
      );
      expect(r.errorKey, isNull);
      final input = r.input!;
      expect(input.whatsappTemplate, 'تذكير: {name}');
      expect(input.centerSharePercent, 20);
      expect(input.reminderMinutes, 30);
      expect(input.theme, SettingsTheme.dark);
      expect(input.brandName, 'مركزي');
      expect(input.brandAccent, '#1a2b3c');
      expect(input.pushDailyDigestEnabled, isFalse);
      expect(input.pushDailyDigestTime, '08:00');
    });

    test('قيم فاسدة ← الحالي ثم الافتراضي (بلا خطأ)', () {
      final r = mergeSettingsForImport(
        fileSettings: {
          'whatsapp_template': '   ',
          'center_share_percent': 150,
          'reminder_minutes': 45,
          'theme': 'neon',
          'brand_accent': '#GGGGGG',
          'push_daily_digest_time': '25:99',
        },
        currentSettings: {
          'whatsapp_template': 'قالب الحالي',
          'center_share_percent': 10,
          'reminder_minutes': 15,
          'theme': 'light',
          'brand_accent': '#00FF00',
          'push_daily_digest_time': '07:30:00',
        },
        teacherId: teacherId,
      );
      expect(r.errorKey, isNull);
      final input = r.input!;
      expect(input.whatsappTemplate, 'قالب الحالي');
      expect(input.centerSharePercent, 10);
      expect(input.reminderMinutes, 15);
      expect(input.theme, SettingsTheme.light);
      expect(input.brandAccent, '#00ff00');
      // وقت الهضم الحالي يُقصّ لـ5 أحرف كما في الويب.
      expect(input.pushDailyDigestTime, '07:30');
    });

    test('بلا حالي وقيم فاسدة ← افتراضيات (0 / auto / 07:30)', () {
      final r = mergeSettingsForImport(
        fileSettings: {
          'whatsapp_template': 'قالب',
          'center_share_percent': -5,
          'reminder_minutes': 7,
          'theme': 'nope',
        },
        currentSettings: null,
        teacherId: teacherId,
      );
      expect(r.errorKey, isNull);
      expect(r.input!.centerSharePercent, 0);
      expect(r.input!.reminderMinutes, 0);
      expect(r.input!.theme, SettingsTheme.auto);
      expect(r.input!.pushDailyDigestEnabled, isTrue);
      expect(r.input!.pushDailyDigestTime, '07:30');
    });

    test('مسار الشعار يبقى الحالي دائمًا حتى لو الملف يحمل غيره', () {
      final r = mergeSettingsForImport(
        fileSettings: {
          'whatsapp_template': 'قالب',
          'brand_logo_path': 'other/logo.png',
        },
        currentSettings: {'brand_logo_path': '$teacherId/logo.png'},
        teacherId: teacherId,
      );
      expect(r.errorKey, isNull);
      expect(r.input!.brandLogoPath, '$teacherId/logo.png');
    });

    test('اسم علامة > 80 حرفًا ← مفتاح التحقق (بلا كتابة)', () {
      final r = mergeSettingsForImport(
        fileSettings: {
          'whatsapp_template': 'قالب',
          'brand_name': 'x' * 81,
        },
        currentSettings: null,
        teacherId: teacherId,
      );
      expect(r.input, isNull);
      expect(r.errorKey, 'settings_settings_api_brand_name_too_long');
    });

    test('settingsUpsertRow: الحقول التسعة فقط + teacher_id', () {
      final r = mergeSettingsForImport(
        fileSettings: {'whatsapp_template': 'قالب', 'theme': 'dark'},
        currentSettings: null,
        teacherId: teacherId,
      );
      final row = settingsUpsertRow(teacherId, r.input!);
      expect(row['teacher_id'], teacherId);
      expect(row.containsKey('last_export_at'), isFalse);
      expect(row.containsKey('portal_link_ttl_days'), isFalse);
      expect(row.containsKey('mascot_accessory'), isFalse);
      expect(row['theme'], 'dark');
      expect(row.length, 10);
    });
  });

  group('صفوف CSV الجديدة', () {
    final l10n = AppLocalizationsAr();

    test('الفواتير: ترتيب الفترة تنازليًا + مبالغ من الرصيد', () {
      final rows = invoicesCsvRows(
        invoices: [
          {
            'id': 'i1',
            'student_id': 's1',
            'group_id': 'g1',
            'period_month': '2026-01',
            'created_at': '2026-01-01T00:00:00Z',
          },
          {
            'id': 'i2',
            'student_id': 's1',
            'group_id': 'g1',
            'period_month': '2026-02',
            'created_at': '2026-02-01T00:00:00Z',
          },
        ],
        balancesByInvoiceId: {
          'i1': {
            'invoice_id': 'i1',
            'total': 400,
            'paid': 100,
            'balance': 300,
          },
          'i2': {
            'invoice_id': 'i2',
            'total': 500,
            'paid': 500,
            'balance': 0,
          },
        },
        studentNames: const {'s1': 'أحمد'},
        studentCodes: const {'s1': 'ST-1'},
        groupNames: const {'g1': 'فيزياء'},
      );
      expect(rows.length, 2);
      expect(rows.first[0], '2026-02'); // الأحدث أولًا
      expect(rows.first[4], 500); // الإجمالي
      expect(rows.first[5], 500); // المدفوع
      expect(rows.first[6], 0); // المتبقي
      expect(rows.last[6], 300);
    });

    test('المدفوعات: تسمية الطريقة + الرجوع للخام عند المجهول', () {
      final rows = paymentsCsvRows(
        l10n: l10n,
        payments: [
          {
            'id': 'p1',
            'invoice_id': 'i1',
            'amount': 250,
            'method': 'cash',
            'paid_on': '2026-02-01',
            'created_at': '2026-02-01T00:00:00Z',
          },
          {
            'id': 'p2',
            'invoice_id': 'i1',
            'amount': 100,
            'method': 'crypto',
            'paid_on': '2026-02-02',
            'created_at': '2026-02-02T00:00:00Z',
          },
        ],
        invoicesById: const {
          'i1': (period: '2026-02', student: 'أحمد'),
        },
      );
      expect(rows.length, 2);
      expect(rows.first[5], 'crypto'); // الأحدث أولًا — الخام كما هو
      expect(rows.last[5], 'كاش');
      expect(rows.last[4], 250);
    });

    test('الحضور: صفوف بلا حالة تُستبعد + تسميات الحالات + الترتيب', () {
      final rows = attendanceCsvRows(
        l10n: l10n,
        rows: [
          {
            'session_id': 'se2',
            'student_id': 's2',
            'status': 'a',
          },
          {'session_id': 'se1', 'student_id': 's1'},
          {
            'session_id': 'se1',
            'student_id': 's1',
            'status': 'p',
          },
          {
            'session_id': 'se1',
            'student_id': 's2',
            'status': 'l',
          },
        ],
        sessionsById: const {
          'se1': (date: '2026-02-01', groupId: 'g1'),
          'se2': (date: '2026-02-02', groupId: 'g1'),
        },
        groupNames: const {'g1': 'فيزياء'},
        studentNames: const {'s1': 'أحمد', 's2': 'سارة'},
      );
      expect(rows.length, 3); // صف بلا حالة مستبعَد
      expect(rows[0][3], 'حاضر');
      expect(rows[1][3], 'متأخر');
      expect(rows[2][3], 'غائب');
    });

    test('المصروفات: ترتيب التاريخ تنازليًا', () {
      final rows = expensesCsvRows(
        expenses: [
          {'expense_date': '2026-01-05', 'kind': 'rent', 'amount': 1000},
          {'expense_date': '2026-02-05', 'kind': 'bills', 'amount': 200},
        ],
      );
      expect(rows.length, 2);
      expect(rows.first[0], '2026-02-05');
      expect(rows.last[2], 1000);
    });
  });

  group('localizeBackupValidationError', () {
    final ar = AppLocalizationsAr();
    final en = AppLocalizationsEn();

    test('version_too_new بمُعامِلات (ar + en)', () {
      final text = localizeBackupValidationError(
        ar,
        const BackupValidationError(
          'settings_settings_api_backup_version_too_new',
          version: 2,
          supported: 1,
        ),
      );
      expect(text, contains('(2)'));
      expect(text, contains('(1)'));
      expect(
        localizeBackupValidationError(
          en,
          const BackupValidationError(
            'settings_settings_api_backup_version_too_new',
            version: 3,
            supported: 1,
          ),
        ),
        contains('3'),
      );
    });

    test('section_not_list بتسمية الجدول المترجمة', () {
      final text = localizeBackupValidationError(
        ar,
        const BackupValidationError(
          'settings_settings_api_backup_section_not_list',
          tableKey: 'students',
        ),
      );
      expect(text, contains('الطلاب'));
    });

    test('المفاتيح بلا مُعامِلات تمرّ كما هي', () {
      expect(
        localizeBackupValidationError(
          ar,
          const BackupValidationError(
            'settings_settings_api_backup_not_json',
          ),
        ),
        ar.settings_settings_api_backup_not_json,
      );
    });
  });
}
