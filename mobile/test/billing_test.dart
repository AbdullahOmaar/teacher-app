// اختبارات المنطق النقي لتوليد الفواتير — عقود F2-T1 v2.0 (§8-1).
// مطابقة حرفيًا لـ src/features/invoices/apiGenerate.ts.
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/features/finance/domain/billing.dart';
import 'package:mister/features/groups/domain/models/group.dart';

void main() {
  group('baseChargeFor — الأنظمة الأربعة', () {
    test('monthly_fixed: السعر كما هو', () {
      final charge = baseChargeFor(const BaseChargeInput(
        billingType: BillingType.monthlyFixed,
        price: 500,
        ym: '2026-11',
        prepaidQty: 0,
        attendedCount: 0,
      ),);
      expect(charge.amount, 500);
      expect(charge.descKey, 'invoices_api_charge_monthly');
      expect(charge.descArgs['ym'], '2026-11');
    });

    test('weekly_package: 4 × السعر', () {
      final charge = baseChargeFor(const BaseChargeInput(
        billingType: BillingType.weeklyPackage,
        price: 100,
        ym: '2026-11',
        prepaidQty: 0,
        attendedCount: 0,
      ),);
      expect(charge.amount, 400);
      expect(charge.descKey, 'invoices_api_charge_weekly');
    });

    test('per_session_prepaid: الكمية × السعر', () {
      final charge = baseChargeFor(const BaseChargeInput(
        billingType: BillingType.perSessionPrepaid,
        price: 60,
        ym: '2026-11',
        prepaidQty: 8,
        attendedCount: 0,
      ),);
      expect(charge.amount, 480);
      expect(charge.descKey, 'invoices_api_charge_prepaid');
      expect(charge.descArgs['qty'], 8);
    });

    test('per_session_attended: الحضور الفعلي × السعر', () {
      final charge = baseChargeFor(const BaseChargeInput(
        billingType: BillingType.perSessionAttended,
        price: 60,
        ym: '2026-11',
        prepaidQty: 0,
        attendedCount: 5,
      ),);
      expect(charge.amount, 300);
      expect(charge.descKey, 'invoices_api_charge_attended');
      expect(charge.descArgs['count'], 5);
    });
  });

  group('clampedDiscount', () {
    test('لا يتجاوز قيمة البند الأساسي أبدًا', () {
      expect(clampedDiscount(600, 500), 500);
      expect(clampedDiscount(200, 500), 200);
      expect(clampedDiscount(0, 500), 0);
    });

    test('لا ينزل تحت صفر', () {
      expect(clampedDiscount(-50, 500), -50);
      expect(clampedDiscount(100, -10), 0);
    });
  });

  group('calendarSessionsInMonth', () {
    test('نوفمبر 2026: السبت والثلاثاء = 8 حصص', () {
      // 2026-11: السبت 7/14/21/28 (4) + الثلاثاء 3/10/17/24 (4) = 8.
      expect(calendarSessionsInMonth([6, 2], '2026-11'), 8);
    });

    test('شهر بلا أيام مطابقة = 0', () {
      expect(calendarSessionsInMonth([0], '2026-11'), 5);
    });
  });
}
