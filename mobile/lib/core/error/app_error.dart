/// مخطط الأخطاء المترجمة — عقود F1-T1 v1.1 (§5).
/// القاعدة الحديدية: لا رسالة خام من الخادم تصل للواجهة أبدًا.
/// كل خطأ يُعرَض بترجمة مفتاح ARB فقط؛ النص الخام يذهب لـ errorReporter للتشخيص.
enum AppErrorKind {
  network,
  timeout,
  auth,
  permission,
  conflict,
  validation,
  sync,
  noTeacher,
  unknown,
}

/// أين يُعرض الخطأ: أوامر ← SnackBar، أخطاء تحميل ← حالة inline داخل الشاشة.
enum DisplayStyle { snackBar, inline }

class AppError implements Exception {
  const AppError({
    required this.kind,
    required this.arbKey,
    this.display = DisplayStyle.snackBar,
    this.postgresCode,
    this.params = const {},
  });

  factory AppError.network() => const AppError(
        kind: AppErrorKind.network,
        arbKey: 'common_network_error',
      );

  factory AppError.timeout() => const AppError(
        kind: AppErrorKind.timeout,
        arbKey: 'common_timeout',
      );

  factory AppError.unknown() => const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'common_unexpected_error',
      );

  /// حالة «بلا مدرّس» المصممة (§9-9 v3.4) — لا مساحة عمل قائمة
  /// بعد (لا مملوكة ولا عضوية نشطة): الواجهة تعرض شاشة إنشاء
  /// الحساب، لا خطأ عامًا. بلا مفتاح ARB جديد: نوع الخطأ (`kind`)
  /// هو الإشارة التي تتفرع عليها الواجهة (F3-T12)؛ والمفتاح
  /// الاحتياطي هو العام القائم.
  factory AppError.noTeacher() => const AppError(
        kind: AppErrorKind.noTeacher,
        arbKey: 'common_unexpected_error',
      );

  /// التعيين من كود Postgres — عقود §5-2.
  /// F3-T4 — غياب المخطط (0074/0085 غير مطبّقة بعد) إشارة صريحة
  /// `common_schema_missing` بدل الخطأ العام: دالة RPC غائبة
  /// (PGRST202/42883 — كاشف isMissingRpcFunction في الويب) أو جدول
  /// غائب (PGRST205/42P01) — المتصل يعرض حالة «قريبًا» المصممة أو
  /// يسقط للمسار القديم. أي كود آخر غير معروف يبقى خطأ عامًا.
  factory AppError.fromPostgresCode(String code) {
    final mapped = switch (code) {
      '23503' => const AppError(
          kind: AppErrorKind.conflict,
          arbKey: 'common_delete_blocked_by_links',
        ),
      '23505' => const AppError(
          kind: AppErrorKind.conflict,
          arbKey: 'common_duplicate_entry',
        ),
      '42501' => const AppError(
          kind: AppErrorKind.permission,
          arbKey: 'common_no_permission',
        ),
      'PGRST202' || '42883' || 'PGRST205' || '42P01' => const AppError(
          kind: AppErrorKind.unknown,
          arbKey: 'common_schema_missing',
        ),
      _ => AppError.unknown(),
    };
    // F3-T5 — يُحفَظ الكود الخام حتى يميّز المتصل غياب مخطط
    // (مثل PGRST205/42P01 — جداول 0074 غير مطبّقة بعد) عن الخطأ
    // العام؛ بلا أي تغيير سلوكي لباقي المتصلين.
    return AppError(
      kind: mapped.kind,
      arbKey: mapped.arbKey,
      display: mapped.display,
      postgresCode: code,
    );
  }

  final AppErrorKind kind;

  /// مفتاح ARB (snake_case كما في ملفَّي الخط ب) — الواجهة تعرض ترجمته فقط.
  final String arbKey;
  final DisplayStyle display;

  /// كود Postgres الخام عند التعيين منه (null = ليس خطأ Postgres) —
  /// لتمييز حالات خاصة (غياب مخطط) دون كشف النص الخام للواجهة.
  final String? postgresCode;

  /// قيم placeholders مفتاح ARB (مثل {max} في أخطاء تحقق الدرجات) —
  /// تُحلّ في `localizeAppError`؛ فارغة لأغلب الأخطاء.
  final Map<String, String> params;

  @override
  String toString() => 'AppError($kind, $arbKey)';
}

/// حالة كل شاشة — واحدة لكل الشاشات (عقود §6).
sealed class UiState<T> {
  const UiState();
  const factory UiState.initial() = UiInitial<T>;
  const factory UiState.loading() = UiLoading<T>;
  const factory UiState.data(T value) = UiData<T>;
  const factory UiState.error(AppError error) = UiError<T>;
}

class UiInitial<T> extends UiState<T> {
  const UiInitial();
}

class UiLoading<T> extends UiState<T> {
  const UiLoading();
}

class UiData<T> extends UiState<T> {
  const UiData(this.value);
  final T value;
}

class UiError<T> extends UiState<T> {
  const UiError(this.error);
  final AppError error;
}
