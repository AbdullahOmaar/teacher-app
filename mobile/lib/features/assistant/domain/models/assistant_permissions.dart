// مصفوفة صلاحيات المساعد المعلنة — عقود v3.1 §9-1
// (من `src/features/assistant/apiAssistant.ts` + `core.ts: buildPermissionMatrix`).
// تُقرأ من الدالة نفسها فلا تنحرف عن سجل الأدوات — معلومة منشورة لا تشغيل،
// فتصل والمساعد مطفأ.

/// مدخل واحد في مصفوفة الصلاحيات: أداة + وصفها المنشور.
class PermissionMatrixEntry {
  const PermissionMatrixEntry({required this.tool, required this.description});

  factory PermissionMatrixEntry.fromJson(Map<String, dynamic> json) {
    return PermissionMatrixEntry(
      tool: json['tool'] is String ? json['tool'] as String : '',
      description:
          json['description'] is String ? json['description'] as String : '',
    );
  }

  final String tool;
  final String description;
}

/// المصفوفة كاملة: قراءات تُنفَّذ مباشرة (direct)، وإجراءات تُقترح أولًا
/// وتحتاج تأكيد المدرّس (confirm).
class AssistantPermissions {
  const AssistantPermissions({
    required this.reads,
    required this.direct,
    required this.confirm,
  });

  factory AssistantPermissions.fromJson(Map<String, dynamic> json) {
    return AssistantPermissions(
      reads: _parseEntries(json['reads']),
      direct: _parseEntries(json['direct']),
      confirm: _parseEntries(json['confirm']),
    );
  }

  final List<PermissionMatrixEntry> reads;
  final List<PermissionMatrixEntry> direct;
  final List<PermissionMatrixEntry> confirm;

  /// مرآة `parseMatrixEntries` في الويب: غير القائمة ← فارغة؛ والمدخل
  /// بلا اسم أداة/وصف نصيّين يُسقَط.
  static List<PermissionMatrixEntry> _parseEntries(Object? value) {
    if (value is! List) return const [];
    final entries = <PermissionMatrixEntry>[];
    for (final raw in value) {
      if (raw is! Map<String, dynamic>) continue;
      if (raw['tool'] is! String || raw['description'] is! String) {
        continue;
      }
      entries.add(PermissionMatrixEntry.fromJson(raw));
    }
    return entries;
  }
}
