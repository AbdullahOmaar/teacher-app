// مسودة إجابات المحاولة على الجهاز — مقابل مفتاح localStorage لكل
// محاولة في الويب (`teacher-app-exam-answers-<attemptId>`). التخزين
// هنا هو SecureKeyValueStore نفسه؛ أي فشل قراءة/كتابة/مسح يُعامَل
// كأن مفيش مسودة، فمفيش حاجة تمنع الإجابة أو التسليم.
import 'dart:convert';

import 'package:mister/features/auth/data/app_lock_service.dart';
import 'package:mister/features/portal/domain/models/exam.dart';

class ExamAnswersStore {
  ExamAnswersStore(this._store);

  final SecureKeyValueStore _store;

  static String keyFor(String attemptId) => 'exam.answers.$attemptId';

  Future<ExamAnswers> read(String attemptId) async {
    try {
      final raw = await _store.read(keyFor(attemptId));
      if (raw == null || raw.isEmpty) return const {};
      final parsed = jsonDecode(raw);
      if (parsed is! Map) return const {};
      return {
        for (final entry in parsed.entries)
          if (entry.key is String && entry.value is String)
            entry.key as String: entry.value as String,
      };
    } catch (_) {
      return const {};
    }
  }

  Future<void> write(String attemptId, ExamAnswers answers) async {
    try {
      await _store.write(keyFor(attemptId), jsonEncode(answers));
    } catch (_) {
      // Best effort — التخزين غير المتاح لا يمنع الإجابة.
    }
  }

  Future<void> clear(String attemptId) async {
    try {
      await _store.delete(keyFor(attemptId));
    } catch (_) {
      // Best effort.
    }
  }
}
