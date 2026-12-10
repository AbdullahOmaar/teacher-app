// حفظ إجابات الامتحان محليًا — مرآة localStorage في ExamPage.tsx
// بنفس المفتاح حرفيًا (teacher-app-exam-answers-<attemptId>): اختيار
// الإجابة يكتب فورًا، واستئناف المحاولة يستعيدها، والتسليم الناجح
// يمسحها. ليست جلسة ولا سرًا — SharedPreferences تفضيل جهاز.
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

abstract class ExamAnswersStore {
  Future<Map<String, String>> load(String attemptId);
  Future<void> save(String attemptId, Map<String, String> answers);
  Future<void> clear(String attemptId);
}

class ExamAnswersStoreImpl implements ExamAnswersStore {
  ExamAnswersStoreImpl([Future<SharedPreferences>? prefs])
      : _prefs = prefs ?? SharedPreferences.getInstance();

  final Future<SharedPreferences> _prefs;

  static String keyFor(String attemptId) =>
      'teacher-app-exam-answers-$attemptId';

  @override
  Future<Map<String, String>> load(String attemptId) async {
    try {
      final raw = (await _prefs).getString(keyFor(attemptId));
      if (raw == null) return {};
      final parsed = jsonDecode(raw);
      if (parsed is! Map) return {};
      return {
        for (final entry in parsed.entries)
          if (entry.value is String)
            entry.key.toString(): entry.value as String,
      };
    } catch (_) {
      // تخزين محلي غير متاح/مشوّه — الامتحان يكمل بلا استعادة.
      return {};
    }
  }

  @override
  Future<void> save(String attemptId, Map<String, String> answers) async {
    try {
      await (await _prefs).setString(keyFor(attemptId), jsonEncode(answers));
    } catch (_) {
      // تجاهل: التخزين المحلي غير متاح (كما الويب).
    }
  }

  @override
  Future<void> clear(String attemptId) async {
    try {
      await (await _prefs).remove(keyFor(attemptId));
    } catch (_) {
      // تجاهل: التخزين المحلي غير متاح (كما الويب).
    }
  }
}

/// وهمي ذاكرة للاختبارات ووضع البيانات الوهمية.
class FakeExamAnswersStore implements ExamAnswersStore {
  final Map<String, Map<String, String>> values = {};

  @override
  Future<Map<String, String>> load(String attemptId) async =>
      Map.of(values[attemptId] ?? const {});

  @override
  Future<void> save(String attemptId, Map<String, String> answers) async {
    values[attemptId] = Map.of(answers);
  }

  @override
  Future<void> clear(String attemptId) async {
    values.remove(attemptId);
  }
}
