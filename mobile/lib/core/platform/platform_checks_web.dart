/// تنفيذ الويب — بلا `dart:io`: الويب ليس أندرويد ولا iOS، فالمستهلكون
/// يرون المنصة `unknown`/null كما في عقودهم (بصمة الأدمن ⇒ unknown،
/// وتوكن الدفع ⇒ لا تسجيل).
bool get isAndroid => false;

/// تنفيذ الويب — بلا `dart:io`.
bool get isIOS => false;
