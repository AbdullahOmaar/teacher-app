import 'package:mister/features/plan/domain/models/plan_limits.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_core_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';

/// نماذج أدمن المنصة: تجاوزات/تدقيق/سماح/خطط/قوالب — عقود §9-4 v3.9.
/// المحلّلات مرآة الويب حرفيًا (`platform-admin/panel.ts` /
/// `plans.ts` / `templates.ts`).
///
/// ملاحظة وضع: `parsePlanFeatures` و`buildTemplateEntitlements`
/// هنا (لا في ملف الدوال النقية) لأن محلّلي `PlanDefinition` و
/// `RoleTemplate` يحتاجانهما — وإلا دار الاستيراد بين الملفين.

/// خريطة بمفاتيح نصية من أي خريطة خام — المفاتيح غير النصية
/// تُحوَّل نصًا (فالمفاتيح المجهولة تُتجاهل لاحقًا بلا كسر).
Map<String, Object?> _stringKeyed(Object? value) {
  if (value is! Map) return const {};
  return {
    for (final e in value.entries) e.key.toString(): e.value,
  };
}

/// تحويل خريطة features الخام (jsonb) إلى حالات صريحة آمنة — مفتاح
/// مجهول أو قيمة غير حالة ثلاثية يُتجاهل بلا كسر.
Map<PageFeatureKey, FeatureStateValue> parsePlanFeatures(Object? data) {
  final out = <PageFeatureKey, FeatureStateValue>{};
  if (data is! Map) return out;
  for (final key in PageFeatureKey.values) {
    final state = FeatureStateValue.fromWire(data[key.wire]);
    if (state != null) out[key] = state;
  }
  return out;
}

/// مدخل تجاوز فردي **للكتابة الإدارية** (RPC `set_account_override`).
///
/// انحراف موثّق عن `OverrideInput` في `entitlements.ts` بالويب
/// (‏`{kind, key, value, expiresAt}` — مدخل الدمج الخالص): كتابة
/// التجاوز تحتاج `teacherId` + `reason` أيضًا (الـRPC يرسلهما
/// دائمًا — `panel.ts: setAccountOverride`)، فمدخل الكتابة هنا
/// كامل. و`AccountOverrideRow` أدناه هو صف القراءة حرفيًا من الويب
/// (‏`OverrideInput` للدمج + ‏`id, reason, createdAt`) — لا يمتد
/// من هذا المدخل.
class OverrideInput {
  const OverrideInput({
    required this.teacherId,
    required this.kind,
    required this.key,
    required this.value,
    required this.reason,
    required this.expiresAt,
  });

  final String teacherId;
  final OverrideKind kind;
  final String key;

  /// الخاصية: بوليان؛ الحد: عدد صحيح ≥ 0 أو null = بلا حد؛
  /// الإعداد: نص من قائمته.
  final Object? value;
  final String reason;

  /// تاريخ الانتهاء — null = دائم؛ المنتهي يُتجاهل في الدمج.
  final String? expiresAt;
}

/// تجاوز قائم لحساب (قراءة الأدمن من account_overrides — 0059).
class AccountOverrideRow {
  const AccountOverrideRow({
    required this.id,
    required this.kind,
    required this.key,
    required this.value,
    required this.reason,
    required this.expiresAt,
    required this.createdAt,
  });

  /// تحويل صف account_overrides الخام — null عند التشوّه.
  static AccountOverrideRow? tryParse(Object? data) {
    if (data is! Map) return null;
    final id = data['id'];
    if (id is! String || id.isEmpty) return null;
    final kind = OverrideKind.fromWire(data['kind']);
    if (kind == null) return null;
    final key = data['key'];
    if (key is! String || key.isEmpty) return null;
    final value = data['value'];
    if (value != null &&
        value is! bool &&
        value is! num &&
        value is! String) {
      return null;
    }
    return AccountOverrideRow(
      id: id,
      kind: kind,
      key: key,
      value: value,
      reason: asStringOrEmpty(data['reason']),
      expiresAt: asText(data['expires_at']),
      createdAt: asStringOrEmpty(data['created_at']),
    );
  }

  final String id;
  final OverrideKind kind;
  final String key;
  final Object? value;
  final String reason;
  final String? expiresAt;
  final String createdAt;
}

/// صف قائمة سماح (0057).
class AllowlistEntry {
  const AllowlistEntry({
    required this.id,
    required this.email,
    required this.phone,
    required this.note,
    required this.createdAt,
  });

  /// تحويل صف teacher_allowlist الخام — الويب يمرّر الحقول كما هي؛
  /// هنا قصّ آمن (معرّف/تاريخ فارغ عند التشوّه، وباقي الحقول null).
  static AllowlistEntry fromRow(Map<String, dynamic> row) => AllowlistEntry(
        id: asStringOrEmpty(row['id']),
        email: asText(row['email']),
        phone: asText(row['phone']),
        note: asText(row['note']),
        createdAt: asStringOrEmpty(row['created_at']),
      );

  final String id;
  final String? email;
  final String? phone;
  final String? note;
  final String createdAt;
}

/// سطر تدقيق واحد كما يرجع من platform_audit_log_list (0066).
class AuditLogRow {
  const AuditLogRow({
    required this.id,
    required this.adminUserId,
    required this.adminLabel,
    required this.action,
    required this.targetTeacherId,
    required this.targetLabel,
    required this.details,
    required this.createdAt,
  });

  /// تحويل سطر تدقيق خام — null عند التشوّه.
  static AuditLogRow? tryParse(Object? data) {
    if (data is! Map) return null;
    final id = data['id'];
    if (id is! String || id.isEmpty) return null;
    final action = data['action'];
    if (action is! String || action.isEmpty) return null;
    final createdAt = data['created_at'];
    if (createdAt is! String || createdAt.isEmpty) return null;
    final detailsRaw = data['details'];
    final details = detailsRaw is Map
        ? detailsRaw.map((k, v) => MapEntry(k.toString(), v))
        : const <String, Object?>{};
    return AuditLogRow(
      id: id,
      adminUserId: asText(data['admin_user_id']),
      adminLabel: asText(data['admin_label']),
      action: action,
      targetTeacherId: asText(data['target_teacher_id']),
      targetLabel: asText(data['target_label']),
      details: details,
      createdAt: createdAt,
    );
  }

  final String id;
  final String? adminUserId;
  final String? adminLabel;
  final String action;
  final String? targetTeacherId;
  final String? targetLabel;
  final Map<String, Object?> details;
  final String createdAt;
}

/// نتيجة قراءة سجل التدقيق — عدّ إجمالي + صفوف الصفحة الحالية.
class AuditLogPage {
  const AuditLogPage({required this.total, required this.rows});

  /// تحويل حمولة platform_audit_log_list الخام — صف مشوّه يُتخطى،
  /// والعدّ الإجمالي يُقرأ آمناً (غيابه = عدد الصفوف الظاهرة).
  static AuditLogPage parse(Object? data) {
    final row = data is Map ? data : const <String, Object?>{};
    final rowsRaw = row['rows'];
    final rows = <AuditLogRow>[];
    if (rowsRaw is List) {
      for (final item in rowsRaw) {
        final parsed = AuditLogRow.tryParse(item);
        if (parsed != null) rows.add(parsed);
      }
    }
    final total = asCount(row['total']);
    return AuditLogPage(
      total: total == 0 ? rows.length : total,
      rows: rows,
    );
  }

  final int total;
  final List<AuditLogRow> rows;
}

/// تعريف خطة كما يحرّره الأدمن (كتالوج — لا اشتراك فردي).
class PlanDefinition {
  const PlanDefinition({
    required this.slug,
    required this.name,
    required this.isPilot,
    required this.isActive,
    required this.sortOrder,
    required this.limits,
    required this.features,
    required this.subscribers,
  });

  /// تحويل صف plans الخام — null عند غياب السلاج.
  static PlanDefinition? tryParse(Object? data, int? subscribers) {
    if (data is! Map) return null;
    final slug = data['slug'];
    if (slug is! String || slug.isEmpty) return null;
    final name = data['name'];
    final sortOrder = data['sort_order'];
    final limitsRaw = data['limits'];
    return PlanDefinition(
      slug: slug,
      name: name is String && name.isNotEmpty ? name : slug,
      isPilot: data['is_pilot'] == true,
      isActive: data['is_active'] != false,
      sortOrder: sortOrder is num && sortOrder.isFinite
          ? sortOrder.floor()
          : 0,
      limits: limitsRaw is Map
          ? PlanLimits.fromJson(
              limitsRaw.cast<String, dynamic>(),
            )
          : const PlanLimits(),
      features: parsePlanFeatures(data['features']),
      subscribers: subscribers,
    );
  }

  final String slug;
  final String name;
  final bool isPilot;
  final bool isActive;
  final int sortOrder;
  final PlanLimits limits;

  /// الحالات الصريحة في الخطة — غياب المفتاح = working (افتراضي السجل).
  final Map<PageFeatureKey, FeatureStateValue> features;

  /// عدد المشتركين الحالي — null عندما يغيب مصدر العدّ فتعرض
  /// الواجهة «—».
  final int? subscribers;
}

/// صف حالة عالمية واحد من feature_states.
class GlobalFeatureState {
  const GlobalFeatureState({
    required this.featureKey,
    required this.state,
    required this.reason,
    required this.updatedAt,
  });

  /// تحويل صف feature_states الخام — null عند التشوّه أو مفتاح مجهول.
  static GlobalFeatureState? tryParse(Object? data) {
    if (data is! Map) return null;
    final featureKey = PageFeatureKey.fromWire(data['feature_key']);
    if (featureKey == null) return null;
    final state = FeatureStateValue.fromWire(data['state']);
    if (state == null) return null;
    return GlobalFeatureState(
      featureKey: featureKey,
      state: state,
      reason: asStringOrEmpty(data['reason']),
      updatedAt: asStringOrEmpty(data['updated_at']),
    );
  }

  final PageFeatureKey featureKey;
  final FeatureStateValue state;
  final String reason;
  final String updatedAt;
}

/// تغيير حالة عالمية واحد معلّق الحفظ.
class FeatureStateChange {
  const FeatureStateChange({required this.featureKey, required this.state});

  final PageFeatureKey featureKey;
  final FeatureStateValue state;
}

/// حمولة قالب كما تُخزَّن في role_templates.entitlements.
class TemplateEntitlements {
  const TemplateEntitlements({
    required this.features,
    required this.limits,
    required this.settings,
  });

  const TemplateEntitlements.empty()
      : features = const {},
        limits = const {},
        settings = const {};

  /// بناء حمولة قالب من خرائط خام — المفاتيح والقيم غير المعروفة
  /// تُسقط بصمت (نفس فلسفة التسامح في دمج الاستحقاقات): قالب لا
  /// يحمل إلا مفاتيح صالحة بقيم صالحة.
  static TemplateEntitlements build({
    required Map<String, Object?> features,
    required Map<String, Object?> limits,
    required Map<String, Object?> settings,
  }) {
    final parsedFeatures = <FeatureKey, bool>{};
    for (final key in FeatureKey.values) {
      final v = features[key.wire];
      if (v is bool) parsedFeatures[key] = v;
    }
    final parsedLimits = <LimitKey, int?>{};
    for (final key in LimitKey.values) {
      final v = limits[key.wire];
      if (v == null) {
        parsedLimits[key] = null;
      } else if (v is num && v == v.floorToDouble() && v >= 0) {
        parsedLimits[key] = v.toInt();
      }
    }
    final parsedSettings = <SettingKey, String>{};
    for (final key in SettingKey.values) {
      final v = settings[key.wire];
      if (v is String &&
          ConfirmationChannel.fromWire(v) != null) {
        parsedSettings[key] = v;
      }
    }
    return TemplateEntitlements(
      features: parsedFeatures,
      limits: parsedLimits,
      settings: parsedSettings,
    );
  }

  /// تحويل قسم entitlements الخام من صف قالب — غير الخريطة ⇒ فارغ.
  static TemplateEntitlements fromRaw(Object? data) {
    if (data is! Map) return const TemplateEntitlements.empty();
    return TemplateEntitlements.build(
      features: _stringKeyed(data['features']),
      limits: _stringKeyed(data['limits']),
      settings: _stringKeyed(data['settings']),
    );
  }

  /// هل حمولة القالب فارغة (بلا أي إدخال)؟ — الخادم يرفضها صراحة.
  bool get isEmpty =>
      features.isEmpty && limits.isEmpty && settings.isEmpty;

  /// حمولة RPC بمفاتيح سلكية (`create/update_role_template`).
  Map<String, Object?> toJson() => {
        'features': {
          for (final e in features.entries) e.key.wire: e.value,
        },
        'limits': {
          for (final e in limits.entries) e.key.wire: e.value,
        },
        'settings': {
          for (final e in settings.entries) e.key.wire: e.value,
        },
      };

  final Map<FeatureKey, bool> features;
  final Map<LimitKey, int?> limits;
  final Map<SettingKey, String> settings;
}

/// قالب دور كما يصل للوحة.
class RoleTemplate {
  const RoleTemplate({
    required this.id,
    required this.slug,
    required this.name,
    required this.description,
    required this.entitlements,
    required this.isActive,
    required this.createdAt,
    required this.updatedAt,
  });

  /// تحويل صف role_templates الخام — null عند التشوّه.
  static RoleTemplate? tryParse(Object? data) {
    if (data is! Map) return null;
    final id = data['id'];
    if (id is! String || id.isEmpty) return null;
    final slug = data['slug'];
    if (slug is! String ||
        !RegExp(r'^[a-z0-9][a-z0-9_-]{0,63}$').hasMatch(slug)) {
      return null;
    }
    final name = data['name'];
    if (name is! String || name.trim().isEmpty) return null;
    return RoleTemplate(
      id: id,
      slug: slug,
      name: name,
      description: asStringOrEmpty(data['description']),
      entitlements: TemplateEntitlements.fromRaw(data['entitlements']),
      isActive: data['is_active'] == true,
      createdAt: asStringOrEmpty(data['created_at']),
      updatedAt: asStringOrEmpty(data['updated_at']),
    );
  }

  final String id;
  final String slug;
  final String name;
  final String description;
  final TemplateEntitlements entitlements;
  final bool isActive;
  final String createdAt;
  final String updatedAt;
}

/// مدخل إنشاء قالب دور (RPC `create_role_template`).
class RoleTemplateInput {
  const RoleTemplateInput({
    required this.slug,
    required this.name,
    required this.description,
    required this.entitlements,
  });

  final String slug;
  final String name;
  final String description;
  final TemplateEntitlements entitlements;
}

/// مدخل تعديل قالب دور (RPC `update_role_template` — استبدال كامل).
class RoleTemplateUpdate {
  const RoleTemplateUpdate({
    required this.templateId,
    required this.name,
    required this.description,
    required this.entitlements,
    required this.isActive,
  });

  final String templateId;
  final String name;
  final String description;
  final TemplateEntitlements entitlements;
  final bool isActive;
}
