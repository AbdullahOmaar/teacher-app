import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/students/data/fake_students_repository.dart';
import 'package:mister/features/students/data/students_repository_impl.dart';
import 'package:mister/features/students/domain/models/student.dart';

/// مسار حفظ الطالب (إنشاء/تعديل) يطبّع الموبايلات ويتحقق منها في
/// طبقة البيانات قبل أي كتابة — مرآة `students/api.ts` في الويب
/// (PAR-03): لا رقم خام يُحفَظ، وغير الصالح يُرفَض بـ AppError
/// بمفتاح ARB مصمم لا بخطأ خام ولا بحفظ صامت.

/// خدمة ملتقطة: تسجّل حمولات الإدراج/التحديث وتعيد صفًا كاملًا.
class _CapturingService implements SupabaseService {
  final List<Map<String, dynamic>> inserted = [];
  final List<Map<String, dynamic>> updated = [];

  Map<String, dynamic> _row(Map<String, dynamic> values) => {
        'id': 's-1',
        'public_code': 'ST1234XY',
        'paused': false,
        'created_at': '2026-01-01T00:00:00.000Z',
        'updated_at': '2026-01-01T00:00:00.000Z',
        ...values,
      };

  @override
  Future<Map<String, dynamic>> insertRow(
    String table,
    Map<String, dynamic> values,
  ) async {
    inserted.add(values);
    return _row(values);
  }

  @override
  Future<Map<String, dynamic>> updateRow(
    String table,
    Map<String, dynamic> values, {
    required Map<String, Object> filters,
  }) async {
    updated.add(values);
    return _row(values);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} غير مستخدمة هنا');
}

void main() {
  group('StudentsRepositoryImpl — الحفظ يطبّع ويرفض', () {
    test('إنشاء بـ +20 ومسافات يُخزَّن 01xxxxxxxxx', () async {
      final service = _CapturingService();
      final repo = StudentsRepositoryImpl(service);
      final saved = await repo.create(
        't-1',
        const StudentInput(
          name: 'طالب',
          phone: '+20 113 430 9805',
          guardianPhone: '1134309806',
        ),
      );
      expect(service.inserted.single['phone'], '01134309805');
      expect(service.inserted.single['guardian_phone'], '01134309806');
      expect(saved.phone, '01134309805');
      expect(saved.guardianPhone, '01134309806');
    });

    test('إنشاء بأرقام عربية مشرقية يُخزَّن لاتينيًا موحّدًا', () async {
      final service = _CapturingService();
      final repo = StudentsRepositoryImpl(service);
      await repo.create(
        't-1',
        const StudentInput(name: 'طالب', phone: '٠١١٣٤٣٠٩٨٠٥'),
      );
      expect(service.inserted.single['phone'], '01134309805');
    });

    test('رقم قصير يُرفَض بمفتاح الطالب ولا يُدرَج شيء', () async {
      final service = _CapturingService();
      final repo = StudentsRepositoryImpl(service);
      await expectLater(
        repo.create('t-1', const StudentInput(name: 'طالب', phone: '12345')),
        throwsA(
          isA<AppError>()
              .having((e) => e.kind, 'kind', AppErrorKind.validation)
              .having((e) => e.arbKey, 'arbKey', 'students_form_phone_error'),
        ),
      );
      expect(service.inserted, isEmpty);
    });

    test('موبايل ولي أمر غير صالح يُرفَض بمفتاح ولي الأمر', () async {
      final service = _CapturingService();
      final repo = StudentsRepositoryImpl(service);
      await expectLater(
        repo.create(
          't-1',
          const StudentInput(
            name: 'طالب',
            phone: '01134309805',
            guardianPhone: '01334309805',
          ),
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'students_form_guardian_phone_error',
          ),
        ),
      );
      expect(service.inserted, isEmpty);
    });

    test('الفارغ مسموح (اختياري) والتعديل يطبّع أيضًا', () async {
      final service = _CapturingService();
      final repo = StudentsRepositoryImpl(service);
      await repo.create('t-1', const StudentInput(name: 'طالب'));
      expect(service.inserted.single['phone'], isNull);
      await repo.update(
        't-1',
        's-1',
        const StudentInput(name: 'طالب', phone: '00201134309805'),
      );
      expect(service.updated.single['phone'], '01134309805');
    });
  });

  group('FakeStudentsRepository — نفس القاعدة في الوضع الوهمي', () {
    late FakeStudentsRepository repo;

    setUp(() {
      FakeDatabase.instance.students.clear();
      repo = FakeStudentsRepository();
    });

    test('الإنشاء يخزّن المطبّع لا الخام', () async {
      final saved = await repo.create(
        't-1',
        const StudentInput(name: 'طالب', phone: '+201134309805'),
      );
      expect(saved.phone, '01134309805');
      expect(FakeDatabase.instance.students.single.phone, '01134309805');
    });

    test('غير الصالح يرمي AppError بالمفتاح ولا يخزّن شيئًا', () async {
      await expectLater(
        repo.create('t-1', const StudentInput(name: 'طالب', phone: '12345')),
        throwsA(
          isA<AppError>()
              .having((e) => e.arbKey, 'arbKey', 'students_form_phone_error'),
        ),
      );
      expect(FakeDatabase.instance.students, isEmpty);
    });

    test('التعديل يطبّع الرقم الجديد', () async {
      final created = await repo.create(
        't-1',
        const StudentInput(name: 'طالب', phone: '01034309805'),
      );
      final updated = await repo.update(
        't-1',
        created.id,
        const StudentInput(name: 'طالب', phone: '١١٣٤٣٠٩٨٠٥'),
      );
      expect(updated.phone, '01134309805');
    });
  });
}
