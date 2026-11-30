import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_core_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_excel.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_labels.dart';
import 'package:mister/l10n/app_localizations.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppLocalizations ar;
  late AppLocalizations en;

  setUpAll(() async {
    ar = await AppLocalizations.delegate.load(const Locale('ar'));
    en = await AppLocalizations.delegate.load(const Locale('en'));
  });

  test('planLabel: known slugs, null/unknown ⇒ noPlan', () {
    expect(planLabel(ar, 'trial'), 'تجريبي');
    expect(planLabel(en, 'trial'), 'Trial');
    expect(planLabel(ar, 'basic'), 'أساسي');
    expect(planLabel(ar, null), 'بلا اشتراك');
    expect(planLabel(en, null), 'No subscription');
    expect(planLabel(ar, 'bogus'), 'بلا اشتراك');
  });

  test('activationChoiceLabel: pro_trial is its own choice', () {
    expect(activationChoiceLabel(ar, ActivationChoice.proTrial), 'تجربة برو — ٣٠ يوم');
    expect(
      activationChoiceLabel(en, ActivationChoice.proTrial),
      'Pro trial — 30 days',
    );
    expect(activationChoiceLabel(ar, ActivationChoice.free), 'مجاني');
    expect(activationChoiceLabel(ar, ActivationChoice.pro), 'احترافي');
  });

  test('featureKeyLabel + pageFeatureKeyLabel incl. personal_page quirk', () {
    expect(featureKeyLabel(ar, FeatureKey.aiAssistant), 'مساعد الذكاء');
    expect(featureKeyLabel(en, FeatureKey.aiAssistant), 'AI assistant');
    expect(featureKeyLabel(ar, FeatureKey.personalPage), 'الصفحة الشخصية العامة');
    // Quirk (web labels.ts): personal_page ⇒ featurePersonalPage,
    // NOT pageFeaturePersonalPage.
    expect(
      pageFeatureKeyLabel(ar, PageFeatureKey.personalPage),
      'الصفحة الشخصية العامة',
    );
    expect(
      pageFeatureKeyLabel(ar, PageFeatureKey.aiAssistant),
      'المساعد الذكي',
    );
    expect(
      pageFeatureKeyLabel(ar, PageFeatureKey.teamAccounts),
      'حسابات الفريق',
    );
  });

  test('featureStateLabel / settingKeyLabel / limitKeyLabel', () {
    expect(featureStateLabel(ar, FeatureStateValue.working), 'شغالة');
    expect(featureStateLabel(ar, FeatureStateValue.hidden), 'مخفية');
    expect(featureStateLabel(en, FeatureStateValue.hidden), 'Hidden');
    expect(
      settingKeyLabel(ar, SettingKey.confirmationChannel),
      'قناة التأكيد الواحدة',
    );
    expect(limitKeyLabel(ar, LimitKey.maxStudents), 'حد الطلاب');
    expect(limitKeyLabel(ar, LimitKey.maxTeamMembers), 'حد أعضاء الفريق');
  });

  test('confirmationChannelLabel + isConfirmationChannelValue', () {
    expect(confirmationChannelLabel(ar, ConfirmationChannel.whatsapp), 'واتساب');
    expect(confirmationChannelLabel(en, ConfirmationChannel.whatsapp), 'WhatsApp');
    expect(isConfirmationChannelValue('whatsapp'), isTrue);
    expect(isConfirmationChannelValue('sms'), isFalse);
    expect(isConfirmationChannelValue(''), isFalse);
  });

  test('overrideKeyLabel: feature/limit/setting/unknown passthrough', () {
    expect(
      overrideKeyLabel(ar, OverrideKind.feature, 'personal_page'),
      'الصفحة الشخصية العامة',
    );
    expect(
      overrideKeyLabel(ar, OverrideKind.feature, 'ai_assistant'),
      'مساعد الذكاء',
    );
    expect(
      overrideKeyLabel(ar, OverrideKind.limit, 'max_students'),
      'حد الطلاب',
    );
    expect(
      overrideKeyLabel(ar, OverrideKind.setting, 'confirmation_channel'),
      'قناة التأكيد الواحدة',
    );
    expect(overrideKeyLabel(ar, OverrideKind.feature, 'unknown_key'), 'unknown_key');
    expect(overrideKeyLabel(ar, OverrideKind.limit, 'unknown_key'), 'unknown_key');
  });

  test('announcementKindLabel: unknown ⇒ general', () {
    expect(announcementKindLabel(ar, 'update'), 'تحديث');
    expect(announcementKindLabel(ar, 'bogus'), 'عام');
    expect(announcementKindLabel(en, 'maintenance'), isNotEmpty);
  });

  test('ticketStatusLabel: unknown ⇒ new', () {
    expect(ticketStatusLabel(ar, 'new'), 'جديدة');
    expect(ticketStatusLabel(ar, 'waiting_teacher'), 'بانتظار رد المدرس');
    expect(ticketStatusLabel(ar, 'bogus'), 'جديدة');
    expect(ticketStatusLabel(en, 'closed'), isNotEmpty);
  });

  test('auditActionLabel: known actions; unknown ⇒ action itself', () {
    expect(auditActionLabel(ar, 'account_activated'), 'تفعيل حساب');
    expect(auditActionLabel(ar, 'trial_extended'), 'تمديد تجربة');
    expect(auditActionLabel(en, 'trial_extended'), 'Trial extended');
    expect(auditActionLabel(ar, 'something_new'), 'something_new');
  });

  test('deviceLabelText: translates both tokens; malformed ⇒ raw', () {
    expect(deviceLabelText(ar, 'chrome / android'), 'كروم — أندرويد');
    expect(deviceLabelText(en, 'chrome / android'), 'Chrome — Android');
    expect(deviceLabelText(ar, 'edge / ios'), 'إيدج — آي أو إس');
    // Unknown tokens returned raw.
    expect(deviceLabelText(ar, 'vivaldi / haiku'), 'vivaldi — haiku');
    // Not exactly two parts ⇒ raw label.
    expect(deviceLabelText(ar, 'chrome'), 'chrome');
    expect(deviceLabelText(ar, 'chrome / android / extra'), 'chrome / android / extra');
    expect(deviceLabelText(ar, ''), '');
  });

  test('buildWorkspacesXlsxRows: headers + rows, empty dates ⇒ —', () {
    final result = buildWorkspacesXlsxRows([
      const PlatformWorkspace(
        teacherId: 't1',
        displayName: 'أحمد',
        handle: 'ahmed',
        ownerEmail: 'ahmed@example.com',
        createdAt: '2026-11-01T00:00:00Z',
        accountActivated: true,
        planSlug: 'trial',
        subscriptionStatus: 'trial',
        trialEndsAt: '2026-12-01T00:00:00Z',
        studentsCount: 42,
        lastActivityAt: '2026-11-29T10:00:00Z',
      ),
      const PlatformWorkspace(
        teacherId: 't2',
        displayName: 'سارة',
        handle: null,
        ownerEmail: 'sara@example.com',
        createdAt: '2026-10-15T00:00:00Z',
        accountActivated: false,
        planSlug: null,
        subscriptionStatus: null,
        trialEndsAt: null,
        studentsCount: 0,
        lastActivityAt: null,
      ),
    ],
    ar,
  );
    expect(result.headers, [
      'الاسم',
      'الإيميل',
      'الباقة',
      'الحالة',
      'الطلاب',
      'آخر نشاط',
      'تاريخ الإنشاء',
    ]);
    expect(result.rows.length, 2);
    expect(result.rows[0][0], 'أحمد');
    expect(result.rows[0][2], 'تجريبي');
    expect(result.rows[0][3], 'مفعّل');
    expect(result.rows[0][5], '٢٩/١١/٢٠٢٦');
    expect(result.rows[1][2], 'بلا اشتراك');
    expect(result.rows[1][3], 'موقوف');
    expect(result.rows[1][5], 'لا نشاط بعد');
  });

  test('allowlistTemplateHeaders: email/phone/note', () {
    expect(allowlistTemplateHeaders(ar), ['البريد الإلكتروني', 'الموبايل', 'ملاحظة']);
    expect(allowlistTemplateHeaders(en), ['Email', 'Mobile', 'Note']);
  });
}
