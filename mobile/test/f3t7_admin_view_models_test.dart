import 'package:mister/features/students/import/domain/import_file_parser.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/platform_admin/data/admin_excel_file_service.dart';
import 'package:mister/features/platform_admin/data/platform_admin_repository.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_core_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_excel_models.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_sections_view_model.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_view_model.dart';
import 'package:mister/features/platform_admin/ui/workspace_manager_view_model.dart';

import 'assistant_test_fakes.dart';

/// اختبارات فيوموديلات أدمن المنصة (F3-T7 — عقود §9-4 v3.9):
/// البوابة بالترتيب الحرفي + حالات الأقسام + الكاش (staleTime
/// ٥ دقائق + إبطال موحّد) + مرشّحات التدقيق + استيراد Excel +
/// أفعال مدير مساحة العمل — كلها على الـFake (حالة الديمو).
void main() {
  final pinnedNow = DateTime(2026, 11, 28, 18, 30);

  ProviderContainer container({
    FakePlatformAdminRepository? repo,
    FakeAuthGateway? auth,
    AdminExcelFileService? excelService,
  }) {
    final created = ProviderContainer(
      overrides: [
        platformAdminRepositoryProvider
            .overrideWithValue(repo ?? FakePlatformAdminRepository()),
        authGatewayProvider.overrideWithValue(
          auth ?? FakeAuthGateway(currentUserId: 'admin-uid'),
        ),
        nowProvider.overrideWithValue(() => pinnedNow),
        if (excelService != null)
          adminExcelFileServiceProvider.overrideWithValue(excelService),
      ],
    );
    addTearDown(created.dispose);
    return created;
  }

  Future<void> until(bool Function() condition, String reason) async {
    for (var i = 0; i < 300; i++) {
      if (condition()) return;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    fail('انتهت المهلة: $reason');
  }

  group('البوابة (بالترتيب الحرفي)', () {
    test('بلا جلسة ⇒ signedOut (لا يُستدعى فحص الأدمن أصلًا)', () async {
      final c = container(auth: FakeAuthGateway(currentUserId: null));
      c.read(platformAdminViewModelProvider);
      await until(
        () =>
            c.read(platformAdminViewModelProvider).gate ==
            AdminGateState.signedOut,
        'gate signedOut',
      );
    });

    test('جلسة + مش أدمن ⇒ denied (شاشة رفض مصممة — بلا خطأ)', () async {
      final c = container(repo: FakePlatformAdminRepository(isAdmin: false));
      c.read(platformAdminViewModelProvider);
      await until(
        () =>
            c.read(platformAdminViewModelProvider).gate ==
            AdminGateState.denied,
        'gate denied',
      );
    });

    test('أدمن ⇒ allowed + النظرة جاهزة + اللوحة «قريبًا» (0090 غائبة)',
        () async {
      final c = container();
      c.read(platformAdminViewModelProvider);
      await until(
        () =>
            c.read(platformAdminViewModelProvider).gate ==
            AdminGateState.allowed,
        'gate allowed',
      );
      await until(
        () => c.read(platformAdminViewModelProvider).overview.isReady,
        'overview ready',
      );
      final state = c.read(platformAdminViewModelProvider);
      expect(state.overview.value?.teachersTotal, 12);
      expect(state.overview.value?.studentsTotal, 480);
      // dashboard() null على الديمو ⇒ قسم «قريبًا» لا خطأ.
      expect(state.dashboard.section, PanelSectionState.comingSoon);
      expect(state.indicators.isReady, isTrue);
      // آخر نسخة احتياطية null ⇒ «لسه مش مفعّلة» (بلا فشل قراءة).
      await until(
        () => !c.read(platformAdminViewModelProvider).backupLoading,
        'backup loaded',
      );
      final afterBackup = c.read(platformAdminViewModelProvider);
      expect(afterBackup.backupFailed, isFalse);
      expect(afterBackup.backupAt, isNull);
    });

    test('مدخل الإعدادات: يظهر للأدمن بس ويفشل مغلقًا', () async {
      final admin = container();
      expect(await admin.read(platformAdminEntryProvider.future), isTrue);
      final notAdmin =
          container(repo: FakePlatformAdminRepository(isAdmin: false));
      expect(await notAdmin.read(platformAdminEntryProvider.future), isFalse);
      final signedOut = container(auth: FakeAuthGateway(currentUserId: null));
      expect(await signedOut.read(platformAdminEntryProvider.future), isFalse);
    });
  });

  group('الكاش (ميثاق الجودة — بند ٣)', () {
    test('staleTime: إعادة التحميل داخل ٥ دقائق لا تعيد قراءة النظرة',
        () async {
      final repo = _CountingAdminRepository();
      final c = container(repo: repo);
      final vm = c.read(platformAdminViewModelProvider.notifier);
      await until(
        () =>
            c.read(platformAdminViewModelProvider).gate ==
            AdminGateState.allowed,
        'gate allowed',
      );
      await until(
        () => c.read(platformAdminViewModelProvider).overview.isReady,
        'overview ready',
      );
      expect(repo.overviewCalls, 1);
      await vm.load();
      expect(repo.overviewCalls, 1, reason: 'داخل النضارة — بلا إعادة قراءة');
      vm.invalidatePanel();
      await until(() => repo.overviewCalls == 2, 'إبطال موحّد يعيد القراءة');
    });
  });

  group('أقسام اللوحة', () {
    test('البدء يحمّل الأقسام: قوالب/سماح/إعلانات/تذاكر جاهزة + خطط جاهزة',
        () async {
      final c = container();
      c.read(platformAdminViewModelProvider);
      await until(
        () =>
            c.read(platformAdminViewModelProvider).gate ==
            AdminGateState.allowed,
        'gate allowed',
      );
      final vm = c.read(platformAdminSectionsViewModelProvider.notifier);
      vm.start();
      await until(
        () =>
            c.read(platformAdminSectionsViewModelProvider).allowlist.isReady,
        'allowlist ready',
      );
      final state = c.read(platformAdminSectionsViewModelProvider);
      expect(state.plans.isReady, isTrue);
      expect(state.plans.value, hasLength(3));
      // 0100 غائبة على الديمو ⇒ الحالات العامة «قريبًا».
      expect(state.globalStates.section, PanelSectionState.comingSoon);
      expect(state.templates.isReady, isTrue);
      expect(state.registration.value, isTrue);
      expect(state.announcements.isReady, isTrue);
      expect(state.tickets.isReady, isTrue);
    });

    test('مرشّحا التدقيق: التغيير يعيد الحدّ لـ٢٠ و«عرض المزيد» يزيده',
        () async {
      final c = container();
      final vm = c.read(platformAdminSectionsViewModelProvider.notifier);
      vm.start();
      await until(
        () => c.read(platformAdminSectionsViewModelProvider).audit.isReady,
        'audit ready',
      );
      vm.auditShowMore();
      expect(c.read(platformAdminSectionsViewModelProvider).auditLimit, 40);
      vm.setAuditFilters(action: 'override_set');
      final state = c.read(platformAdminSectionsViewModelProvider);
      expect(state.auditLimit, 20);
      expect(state.auditAction, 'override_set');
    });

    test('استيراد Excel: اختيار + تشغيل ⇒ ملخص وصفوف مستوردة في الـFake',
        () async {
      final repo = FakePlatformAdminRepository();
      final c = container(repo: repo, excelService: _StubExcelService());
      final vm = c.read(platformAdminSectionsViewModelProvider.notifier);
      vm.start();
      await until(
        () => c.read(platformAdminSectionsViewModelProvider).allowlist.isReady,
        'allowlist ready',
      );
      await vm.chooseExcelFile();
      var state = c.read(platformAdminSectionsViewModelProvider);
      expect(state.excelFile, isNotNull);
      expect(state.excelNoColumns, isFalse);
      await vm.runExcelImport();
      state = c.read(platformAdminSectionsViewModelProvider);
      expect(state.excelSummary, isNotNull);
      expect(state.excelSummary!.added, 1);
      expect(repo.importedEntries, hasLength(1));
      expect(repo.importedEntries.single.email, 'new@x.com');
    });

    test('تسجيل مدرّس جديد عبر الفيوموديل ⇒ ok + إبطال موحّد', () async {
      final c = container();
      final vm = c.read(platformAdminSectionsViewModelProvider.notifier);
      final result = await vm.registerTeacher(
        const RegisterTeacherInput(
          displayName: 'مدرّس جديد',
          email: 'new@x.com',
          phone: '',
          password: 'password123',
          choice: ActivationChoice.proTrial,
        ),
      );
      expect(result, isA<RegisterTeacherOk>());
    });
  });

  group('مدير مساحة العمل', () {
    test('t2 غير المفعّلة: التحميل + التفعيل المباشر يعمل', () async {
      final c = container();
      final provider = workspaceManagerViewModelProvider('t2');
      c.read(provider.notifier);
      await until(
        () => c.read(provider) is UiData<WorkspaceManagerData>,
        'manager data',
      );
      final data = (c.read(provider) as UiData<WorkspaceManagerData>).value;
      expect(data.workspace!.accountActivated, isFalse);
      expect(data.overrides.isReady, isTrue);
      final vm = c.read(provider.notifier);
      expect(await vm.setAccountActivated(true, 'اعتماد'), isTrue);
    });

    test('تمديد التجربة/التفعيل بالاختيارات: مهاجرة غائبة ⇒ فشل مصمم بلا رمي',
        () async {
      final c = container();
      final provider = workspaceManagerViewModelProvider('t1');
      c.read(provider.notifier);
      await until(
        () => c.read(provider) is UiData<WorkspaceManagerData>,
        'manager data',
      );
      final vm = c.read(provider.notifier);
      // الـFake يرمي 42883 (0090 غائبة) ⇒ الـVM يرجع null/false.
      expect(await vm.extendTrial(30, 'تمديد'), isNull);
      expect(
        await vm.activateTeacher(ActivationChoice.pro, 'تفعيل'),
        isFalse,
      );
    });
  });

  group('قياس أداء موثّق (ميثاق الجودة — بند ١)', () {
    test('زمن البوابة + تحميل اللوحة على بيانات Fake', () async {
      final stopwatch = Stopwatch()..start();
      final c = container();
      c.read(platformAdminViewModelProvider);
      await until(
        () =>
            c.read(platformAdminViewModelProvider).gate ==
            AdminGateState.allowed,
        'gate allowed',
      );
      c.read(platformAdminSectionsViewModelProvider.notifier).start();
      await until(
        () =>
            c.read(platformAdminViewModelProvider).overview.isReady &&
            c
                .read(platformAdminSectionsViewModelProvider)
                .allowlist
                .isReady,
        'panel loaded',
      );
      stopwatch.stop();
      // الرقم يُطبع لتوثيقه في جسم الـPR (بيئة اختبار ويدجت —
      // بيانات Fake بلا شبكة؛ ليس قياس جهاز حقيقي).
      // ignore: avoid_print
      print(
        'F3-T7 PERF gate+panel load (fake data, test env): '
        '${stopwatch.elapsedMilliseconds}ms',
      );
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 5)));
    });
  });
}

/// عدّاد قراءات النظرة العامة لاختبار نضارة الكاش.
class _CountingAdminRepository extends FakePlatformAdminRepository {
  int overviewCalls = 0;

  @override
  Future<PlatformOverview> overview() {
    overviewCalls++;
    return super.overview();
  }
}

/// خدمة Excel بديلة: ملف CSV جاهز بصف واحد صالح.
class _StubExcelService implements AdminExcelFileService {
  @override
  Future<ParsedAllowlistFile?> pickAndParseAllowlistFile() async =>
      const ParsedAllowlistFile(
        fileName: 'list.csv',
        headers: ['email', 'phone', 'note'],
        rawRows: [
          ['new@x.com', '', ''],
        ],
      );

  @override
  Future<void> shareXlsx({
    required String fileName,
    required String sheetName,
    required List<String> headers,
    required List<List<Object>> rows,
  }) async {}

  @override
  Future<ParsedImportFile?> pickAndParseStudentFile() async => null;

  @override
  Future<void> shareCsv({
    required String fileName,
    required String content,
  }) async {}
}
