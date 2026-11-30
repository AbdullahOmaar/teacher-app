import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/plan/data/plan_repository.dart';
import 'package:mister/features/plan/domain/models/entitlements.dart';
import 'package:mister/features/plan/domain/models/subscription.dart';
import 'package:mister/features/plan/domain/models/usage.dart';

/// تنفيذ PlanRepository الحقيقي — عقود §9-10 (v3.4).
/// الـRPCs الثلاثة (`my_subscription`/`effective_entitlements`/
/// `usage_summary`) بشكل 0059/0062/0063 على الديمو (بلا `states`/
/// `unlock_plans` حتى تُطبَّق 0100 — المحلّلات تتسامح مع غيابهما).
/// غياب الـRPC (PGRST202/42P01 ⇒ `common_schema_missing`) ⇒ null
/// (بطاقة/شارة تُخفى بأدب — مرآة `isMissingRpcFunction ⇒ null`
/// في الويب)؛ أي خطأ آخر (شبكة/صلاحيات/…) ينتشر كما هو.
class PlanRepositoryImpl implements PlanRepository {
  PlanRepositoryImpl(this._service);

  final SupabaseService _service;

  @override
  Future<Subscription?> mySubscription(String teacherId) async {
    final row = await _rpcOrNull(
      () => _service.rpc('my_subscription', {'p_teacher_id': teacherId}),
    );
    return row == null ? null : Subscription.tryParse(row);
  }

  @override
  Future<EffectiveEntitlements?> myEntitlements(String teacherId) async {
    final row = await _rpcOrNull(
      () => _service.rpc(
        'effective_entitlements',
        {'p_teacher_id': teacherId},
      ),
    );
    return row == null ? null : EffectiveEntitlements.tryParse(row);
  }

  @override
  Future<UsageSummary?> usageSummary(String teacherId) async {
    final row = await _rpcOrNull(
      () => _service.rpc('usage_summary', {'p_teacher_id': teacherId}),
    );
    return row == null ? null : UsageSummary.tryParse(row);
  }

  /// غياب الـRPC ⇒ null؛ أي خطأ آخر يُعاد كما هو (بلا ابتلاع صامت).
  Future<Map<String, dynamic>?> _rpcOrNull(
    Future<Map<String, dynamic>?> Function() call,
  ) async {
    try {
      return await call();
    } on AppError catch (e) {
      if (e.arbKey == 'common_schema_missing') return null;
      rethrow;
    }
  }
}
