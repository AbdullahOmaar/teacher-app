import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/data/teacher_repository_impl.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';
import 'package:mister/features/profile/data/fake_handle_service.dart';
import 'package:mister/features/profile/data/fake_profile_repository.dart';
import 'package:mister/features/profile/data/handle_service.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/data/profile_repository_impl.dart';
import 'package:mister/features/profile/data/profile_save_service.dart';

import 'data_layer_test.dart' show FakeSupabaseService;

const _t1 = 'teacher-1';
const _t2 = 'teacher-2';

Map<String, dynamic> _profileRow({
  String teacherId = _t1,
  String slug = 'ahmed-math',
  String? headline = 'معلم رياضيات',
  String? bio,
  String? cover,
  bool isPublic = true,
}) =>
    {
      'teacher_id': teacherId,
      'slug': slug,
      'headline': headline,
      'bio': bio,
      'cover_image_url': cover,
      'is_public': isPublic,
      'created_at': '2026-01-01T00:00:00Z',
      'updated_at': '2026-01-01T00:00:00Z',
    };

Map<String, dynamic> _postRow({
  String id = 'p1',
  String teacherId = _t1,
  String title = 'منشور',
  String createdAt = '2026-01-01T00:00:00Z',
  bool isPublished = true,
}) =>
    {
      'id': id,
      'teacher_id': teacherId,
      'title': title,
      'body': 'نص المنشور',
      'is_published': isPublished,
      'sort_order': 0,
      'created_at': createdAt,
      'updated_at': createdAt,
    };

Map<String, dynamic> _contentRow({
  String id = 'c1',
  String teacherId = _t1,
  String kind = 'book',
  int sortOrder = 0,
  String createdAt = '2026-01-01T00:00:00Z',
}) =>
    {
      'id': id,
      'teacher_id': teacherId,
      'kind': kind,
      'title': 'عنصر',
      'description': null,
      'body': kind == 'article' ? 'نص' : null,
      'external_url': kind == 'article' ? null : 'https://example.com/x',
      'is_published': true,
      'sort_order': sortOrder,
      'created_at': createdAt,
      'updated_at': createdAt,
    };

Map<String, dynamic> _ratingRow({
  String id = 'r1',
  String teacherId = _t1,
  bool isHidden = false,
  String createdAt = '2026-01-01T00:00:00Z',
}) =>
    {
      'id': id,
      'teacher_id': teacherId,
      'student_id': 'student-1',
      'reviewer_kind': 'guardian',
      'guardian_id': 'guardian-1',
      'stars': 5,
      'comment': 'ممتاز',
      'is_hidden': isHidden,
      'created_at': createdAt,
      'updated_at': createdAt,
    };

/// خدمة بلا عمود handle — تحاكي قاعدة قبل 0085 (PGRST204 ⇒ خطأ عام).
class _NoHandleColumnService extends FakeSupabaseService {
  @override
  Future<List<Map<String, dynamic>>> select(
    String table, {
    required String columns,
    required Map<String, Object> filters,
  }) async {
    if (columns.contains('handle')) {
      throw const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'common_unexpected_error',
      );
    }
    return super.select(table, columns: columns, filters: filters);
  }

  @override
  Future<List<Map<String, dynamic>>> selectIn(
    String table, {
    required String columns,
    required Map<String, Object> filters,
    required String inColumn,
    required List<Object> inValues,
  }) async {
    if (columns.contains('handle')) {
      throw const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'common_unexpected_error',
      );
    }
    return super.selectIn(
      table,
      columns: columns,
      filters: filters,
      inColumn: inColumn,
      inValues: inValues,
    );
  }
}

/// فحص السلاج الودود يفشل (شبكة) — الحفظ نفسه هو الحاكم.
class _SlugCheckFailingRepository extends FakeProfileRepository {
  @override
  Future<bool> isSlugTakenByOther(String teacherId, String slug) async {
    throw AppError.network();
  }
}

/// الادعاء يختفي بين الفحص والادعاء — سقوط للمسار القديم.
class _ClaimMissingHandleService extends FakeHandleService {
  @override
  Future<String> claimHandle(String teacherId, String handle) async {
    throw const AppError(
      kind: AppErrorKind.unknown,
      arbKey: 'common_schema_missing',
    );
  }
}

void main() {
  group('ProfileRepositoryImpl — قراءات', () {
    test('myProfile يرجع الملف أو null — maybeSingle', () async {
      final service = FakeSupabaseService();
      final repo = ProfileRepositoryImpl(service);
      expect(await repo.myProfile(_t1), isNull);
      service.tables['teacher_profiles'] = [_profileRow()];
      final profile = await repo.myProfile(_t1);
      expect(profile, isNotNull);
      expect(profile!.slug, 'ahmed-math');
      expect(profile.isPublic, isTrue);
      expect(await repo.myProfile(_t2), isNull);
    });

    test('isSlugTakenByOther يستبعد صاحب المعرّف نفسه', () async {
      final service = FakeSupabaseService();
      service.tables['teacher_profiles'] = [
        _profileRow(teacherId: _t1, slug: 'ahmed-math'),
        _profileRow(teacherId: _t2, slug: 'other-slug'),
      ];
      final repo = ProfileRepositoryImpl(service);
      expect(await repo.isSlugTakenByOther(_t1, 'ahmed-math'), isFalse);
      expect(await repo.isSlugTakenByOther(_t1, 'other-slug'), isTrue);
      expect(await repo.isSlugTakenByOther(_t1, 'free-slug'), isFalse);
    });

    test('myPosts الأحدث أولاً رغم ترتيب الجدول', () async {
      final service = FakeSupabaseService();
      service.tables['teacher_profile_posts'] = [
        _postRow(id: 'old', createdAt: '2026-01-01T00:00:00Z'),
        _postRow(id: 'new', createdAt: '2026-01-02T00:00:00Z'),
        _postRow(id: 'other', teacherId: _t2),
      ];
      final repo = ProfileRepositoryImpl(service);
      final posts = await repo.myPosts(_t1);
      expect(posts.map((p) => p.id).toList(), ['new', 'old']);
    });

    test('myContent نوع ثم ترتيب ثم الأحدث', () async {
      final service = FakeSupabaseService();
      service.tables['teacher_profile_content'] = [
        _contentRow(id: 'c1', kind: 'book', sortOrder: 2),
        _contentRow(id: 'c2', kind: 'article', sortOrder: 5),
        _contentRow(
          id: 'c3',
          kind: 'book',
          sortOrder: 1,
          createdAt: '2026-01-03T00:00:00Z',
        ),
      ];
      final repo = ProfileRepositoryImpl(service);
      final items = await repo.myContent(_t1);
      expect(items.map((c) => c.id).toList(), ['c2', 'c3', 'c1']);
    });

    test('myRatings كلها بما فيها المخفية — الأحدث أولاً', () async {
      final service = FakeSupabaseService();
      service.tables['teacher_profile_ratings'] = [
        _ratingRow(id: 'r1', createdAt: '2026-01-01T00:00:00Z'),
        _ratingRow(
          id: 'r2',
          isHidden: true,
          createdAt: '2026-01-02T00:00:00Z',
        ),
      ];
      final repo = ProfileRepositoryImpl(service);
      final ratings = await repo.myRatings(_t1);
      expect(ratings.map((r) => r.id).toList(), ['r2', 'r1']);
      expect(ratings.first.isHidden, isTrue);
    });
  });

  group('ProfileRepositoryImpl — upsertProfile', () {
    test('يقصّ الفارغ ⇒ null ويضبط updated_at من العميل', () async {
      final service = FakeSupabaseService();
      final repo = ProfileRepositoryImpl(service);
      await repo.upsertProfile(
        _t1,
        const ProfileUpsertInput(
          slug: 'ahmed-math',
          headline: '  ',
          bio: ' نبذة ',
          coverImageUrl: '',
          isPublic: true,
        ),
      );
      expect(service.inserts, hasLength(1));
      final values = service.inserts.single.values;
      expect(values['teacher_id'], _t1);
      expect(values['slug'], 'ahmed-math');
      expect(values['headline'], isNull);
      expect(values['bio'], 'نبذة');
      expect(values['cover_image_url'], isNull);
      expect(values['is_public'], isTrue);
      expect(values['updated_at'], isA<String>());
    });

    test('غلاف غير آمن ⇒ profile_err_url_invalid بلا أي نداء', () async {
      final service = FakeSupabaseService();
      final repo = ProfileRepositoryImpl(service);
      await expectLater(
        repo.upsertProfile(
          _t1,
          const ProfileUpsertInput(
            slug: 'ahmed-math',
            coverImageUrl: 'javascript:alert(1)',
            isPublic: true,
          ),
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'profile_err_url_invalid',
          ),
        ),
      );
      expect(service.inserts, isEmpty);
    });

    test('تعارض التفرد (23505) ⇒ profile_err_slug_taken', () async {
      final service = FakeSupabaseService()
        ..errorToThrow = const AppError(
          kind: AppErrorKind.conflict,
          arbKey: 'common_duplicate_entry',
        );
      final repo = ProfileRepositoryImpl(service);
      await expectLater(
        repo.upsertProfile(
          _t1,
          const ProfileUpsertInput(slug: 'ahmed-math', isPublic: true),
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'profile_err_slug_taken',
          ),
        ),
      );
    });

    test('خطأ عام ⇒ save_generic؛ والشبكة/غياب المخطط يُعادان كما هما',
        () async {
      final service = FakeSupabaseService();
      final repo = ProfileRepositoryImpl(service);
      const input = ProfileUpsertInput(slug: 'ahmed-math', isPublic: true);

      service.errorToThrow = AppError.unknown();
      await expectLater(
        repo.upsertProfile(_t1, input),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'profile_err_save_generic',
          ),
        ),
      );
      service.errorToThrow = AppError.network();
      await expectLater(
        repo.upsertProfile(_t1, input),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'common_network_error',
          ),
        ),
      );
      service.errorToThrow = const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'common_schema_missing',
      );
      await expectLater(
        repo.upsertProfile(_t1, input),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'common_schema_missing',
          ),
        ),
      );
    });
  });

  group('ProfileRepositoryImpl — منشورات ومحتوى', () {
    test('createPost يرفض الإدخال الفارغ قبل أي نداء', () async {
      final service = FakeSupabaseService();
      final repo = ProfileRepositoryImpl(service);
      await expectLater(
        repo.createPost(
          _t1,
          const PostInput(title: ' ', body: 'نص', isPublished: true),
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'profile_err_title_required',
          ),
        ),
      );
      expect(service.inserts, isEmpty);
    });

    test('createPost/updatePost يرسلان القيم حرفيًا + updated_at', () async {
      final service = FakeSupabaseService();
      final repo = ProfileRepositoryImpl(service);
      await repo.createPost(
        _t1,
        const PostInput(title: 'عنوان', body: 'نص', isPublished: false),
      );
      expect(service.inserts.single.table, 'teacher_profile_posts');
      expect(service.inserts.single.values['title'], 'عنوان');
      expect(service.inserts.single.values['is_published'], isFalse);
      await repo.updatePost(
        'p1',
        const PostInput(title: 'عنوان2', body: 'نص2', isPublished: true),
      );
      expect(service.updates.single.table, 'teacher_profile_posts');
      expect(service.updates.single.filters, {'id': 'p1'});
      expect(service.updates.single.values['updated_at'], isA<String>());
    });

    test('createContent يجبر body/external_url حسب النوع', () async {
      final service = FakeSupabaseService();
      final repo = ProfileRepositoryImpl(service);
      await repo.createContent(
        _t1,
        const ContentInput(
          kind: ProfileContentKind.article,
          title: 'مقال',
          body: 'نص المقال',
          externalUrl: 'https://example.com/ignored',
          isPublished: true,
        ),
      );
      final article = service.inserts.single.values;
      expect(article['body'], 'نص المقال');
      expect(article['external_url'], isNull);
      await repo.createContent(
        _t1,
        const ContentInput(
          kind: ProfileContentKind.book,
          title: 'كتاب',
          body: 'نص مهمل',
          externalUrl: 'https://example.com/b.pdf',
          isPublished: true,
        ),
      );
      final book = service.inserts[1].values;
      expect(book['body'], isNull);
      expect(book['external_url'], 'https://example.com/b.pdf');
    });

    test('createContent يرفض إدخالًا فاسدًا قبل أي نداء', () async {
      final service = FakeSupabaseService();
      final repo = ProfileRepositoryImpl(service);
      await expectLater(
        repo.createContent(
          _t1,
          const ContentInput(
            kind: ProfileContentKind.book,
            title: 'كتاب',
            isPublished: true,
          ),
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'profile_err_url_invalid',
          ),
        ),
      );
      expect(service.inserts, isEmpty);
    });

    test('حذف المنشور/المحتوى يكمل بلا خطأ', () async {
      final service = FakeSupabaseService();
      final repo = ProfileRepositoryImpl(service);
      await repo.deletePost('p1');
      await repo.deleteContent('c1');
    });

    test('خطأ حفظ المنشور ⇒ save_generic', () async {
      final service = FakeSupabaseService()..errorToThrow = AppError.unknown();
      final repo = ProfileRepositoryImpl(service);
      await expectLater(
        repo.createPost(
          _t1,
          const PostInput(title: 'عنوان', body: 'نص', isPublished: true),
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'profile_err_save_generic',
          ),
        ),
      );
    });
  });

  group('ProfileRepositoryImpl — setRatingHidden', () {
    test('ينادي RPC بالبارامترات حرفيًا', () async {
      final service = FakeSupabaseService();
      final repo = ProfileRepositoryImpl(service);
      await repo.setRatingHidden('r1', true);
      expect(service.rpcCalls, hasLength(1));
      expect(service.rpcCalls.single.name, 'set_teacher_rating_hidden');
      expect(
        service.rpcCalls.single.params,
        {'p_rating_id': 'r1', 'p_hidden': true},
      );
    });

    test('خطأ RPC ⇒ save_generic', () async {
      final service = FakeSupabaseService()..errorToThrow = AppError.unknown();
      final repo = ProfileRepositoryImpl(service);
      await expectLater(
        repo.setRatingHidden('r1', true),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'profile_err_save_generic',
          ),
        ),
      );
    });
  });

  group('HandleServiceImpl', () {
    test('checkHandleAvailability يطبّع ويرجع الحمولة المصفاة', () async {
      final service = FakeSupabaseService();
      service.rpcResults['handle_availability'] = {
        'available': false,
        'reason': 'taken',
        'handle': 'ahmed.math',
      };
      final handleService = HandleServiceImpl(service);
      final result =
          await handleService.checkHandleAvailability('  Ahmed.Math ');
      expect(result, isNotNull);
      expect(result!.available, isFalse);
      expect(result.reason, HandleAvailabilityReason.taken);
      expect(service.rpcCalls.single.name, 'handle_availability');
      expect(service.rpcCalls.single.params, {'p_handle': 'ahmed.math'});
    });

    test('غياب الدالة ⇒ null؛ وحمولة مشوّهة ⇒ null', () async {
      final service = FakeSupabaseService()
        ..errorToThrow = const AppError(
          kind: AppErrorKind.unknown,
          arbKey: 'common_schema_missing',
        );
      final handleService = HandleServiceImpl(service);
      expect(await handleService.checkHandleAvailability('ahmed'), isNull);
      final okService = FakeSupabaseService();
      okService.rpcResults['handle_availability'] = {'available': true};
      expect(
        await HandleServiceImpl(okService).checkHandleAvailability('ahmed'),
        isNull,
      );
    });

    test('خطأ شبكة في الفحص يصعد كما هو', () async {
      final service = FakeSupabaseService()..errorToThrow = AppError.network();
      await expectLater(
        HandleServiceImpl(service).checkHandleAvailability('ahmed'),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'common_network_error',
          ),
        ),
      );
    });

    test('claimHandle يرجع الاسم المُدّعى أو المطبّع', () async {
      final service = FakeSupabaseService();
      service.rpcResults['set_teacher_handle'] = {'handle': 'claimed.name'};
      final handleService = HandleServiceImpl(service);
      expect(
        await handleService.claimHandle(_t1, '  Claimed.Name '),
        'claimed.name',
      );
      expect(service.rpcCalls.single.params, {
        'p_teacher_id': _t1,
        'p_handle': 'claimed.name',
      });
      final bareService = FakeSupabaseService();
      expect(
        await HandleServiceImpl(bareService).claimHandle(_t1, 'Ahmed.Math'),
        'ahmed.math',
      );
    });

    test('claimHandle: غياب الدالة يصعد؛ والتفرد ⇒ taken؛ والعام ⇒ generic',
        () async {
      final service = FakeSupabaseService();
      final handleService = HandleServiceImpl(service);

      service.errorToThrow = const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'common_schema_missing',
      );
      await expectLater(
        handleService.claimHandle(_t1, 'ahmed'),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'common_schema_missing',
          ),
        ),
      );
      service.errorToThrow = const AppError(
        kind: AppErrorKind.conflict,
        arbKey: 'common_duplicate_entry',
      );
      await expectLater(
        handleService.claimHandle(_t1, 'ahmed'),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'profile_err_slug_taken',
          ),
        ),
      );
      service.errorToThrow = AppError.unknown();
      await expectLater(
        handleService.claimHandle(_t1, 'ahmed'),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'profile_err_save_generic',
          ),
        ),
      );
    });
  });

  group('ProfileSaveService — تنسيق الحفظ (§6)', () {
    test('مسار 0085 السعيد: فحص ⇒ ادعاء ⇒ upsert ويرجع الاسم', () async {
      final repo = FakeProfileRepository();
      final handles = FakeHandleService();
      final saver = ProfileSaveService(repo, handles);
      final slug = await saver.saveProfile(
        teacherId: _t1,
        typedHandle: 'ahmed.math',
        headline: 'معلم',
        coverImageUrl: 'https://example.com/cover.png',
        isPublic: true,
      );
      expect(slug, 'ahmed.math');
      expect(handles.claimed[_t1], 'ahmed.math');
      expect(repo.profile!.slug, 'ahmed.math');
      expect(repo.profile!.headline, 'معلم');
    });

    test('own_current يمرّ للادعاء رغم available=false', () async {
      final repo = FakeProfileRepository();
      final handles = FakeHandleService()
        ..availability['ahmed.math'] = const HandleAvailability(
          available: false,
          reason: HandleAvailabilityReason.ownCurrent,
          handle: 'ahmed.math',
        );
      final slug = await ProfileSaveService(repo, handles).saveProfile(
        teacherId: _t1,
        typedHandle: 'ahmed.math',
        isPublic: false,
      );
      expect(slug, 'ahmed.math');
    });

    test('أسباب الرفض تترجم: taken/reserved/invalid', () async {
      Future<void> expectReason(
        HandleAvailabilityReason reason,
        String arbKey,
      ) async {
        final repo = FakeProfileRepository();
        final handles = FakeHandleService()
          ..availability['zxcv'] = HandleAvailability(
            available: false,
            reason: reason,
            handle: 'zxcv',
          );
        await expectLater(
          ProfileSaveService(repo, handles).saveProfile(
            teacherId: _t1,
            typedHandle: 'zxcv',
            isPublic: true,
          ),
          throwsA(
            isA<AppError>().having((e) => e.arbKey, 'arbKey', arbKey),
          ),
        );
      }

      await expectReason(
        HandleAvailabilityReason.taken,
        'profile_err_slug_taken',
      );
      await expectReason(
        HandleAvailabilityReason.reserved,
        'profile_err_slug_reserved',
      );
      await expectReason(
        HandleAvailabilityReason.invalid,
        'profile_err_slug_invalid',
      );
    });

    test('اسم محجوز محليًا أو صيغة فاسدة يُرفض قبل أي ادعاء', () async {
      final repo = FakeProfileRepository();
      final handles = FakeHandleService();
      final saver = ProfileSaveService(repo, handles);
      await expectLater(
        saver.saveProfile(
          teacherId: _t1,
          typedHandle: 'admin',
          isPublic: true,
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'profile_err_slug_reserved',
          ),
        ),
      );
      await expectLater(
        saver.saveProfile(
          teacherId: _t1,
          typedHandle: 'ab',
          isPublic: true,
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'profile_err_slug_invalid',
          ),
        ),
      );
      expect(handles.claimed, isEmpty);
    });

    test('غلاف غير آمن يُرفض قبل الفحص والادعاء', () async {
      final repo = FakeProfileRepository();
      final handles = FakeHandleService();
      await expectLater(
        ProfileSaveService(repo, handles).saveProfile(
          teacherId: _t1,
          typedHandle: 'ahmed.math',
          coverImageUrl: 'javascript:alert(1)',
          isPublic: true,
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'profile_err_url_invalid',
          ),
        ),
      );
      expect(handles.claimed, isEmpty);
      expect(repo.profile, isNull);
    });

    test('غياب 0085 ⇒ مسار سلاج قديم (تطبيع + فحص ودود)', () async {
      final repo = FakeProfileRepository();
      final handles = FakeHandleService()..functionsMissing = true;
      final slug = await ProfileSaveService(repo, handles).saveProfile(
        teacherId: _t1,
        typedHandle: 'Ahmed Math',
        isPublic: true,
      );
      expect(slug, 'ahmed-math');
      expect(repo.profile!.slug, 'ahmed-math');
      expect(handles.claimed, isEmpty);
    });

    test('مسار قديم: سلاج مستخدم لحساب آخر ⇒ taken', () async {
      final repo = FakeProfileRepository()..slugOwners['ahmed-math'] = _t2;
      final handles = FakeHandleService()..functionsMissing = true;
      await expectLater(
        ProfileSaveService(repo, handles).saveProfile(
          teacherId: _t1,
          typedHandle: 'Ahmed Math',
          isPublic: true,
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'profile_err_slug_taken',
          ),
        ),
      );
    });

    test('فشل فحص الإتاحة (شبكة) ⇒ مسار قديم لا منع', () async {
      final repo = FakeProfileRepository();
      final handles = FakeHandleService()..errorToThrow = AppError.network();
      final slug = await ProfileSaveService(repo, handles).saveProfile(
        teacherId: _t1,
        typedHandle: 'Ahmed Math',
        isPublic: true,
      );
      expect(slug, 'ahmed-math');
    });

    test('فشل الفحص الودود (شبكة) لا يمنع — الحفظ هو الحاكم', () async {
      final repo = _SlugCheckFailingRepository();
      final handles = FakeHandleService()..functionsMissing = true;
      final slug = await ProfileSaveService(repo, handles).saveProfile(
        teacherId: _t1,
        typedHandle: 'Ahmed Math',
        isPublic: true,
      );
      expect(slug, 'ahmed-math');
    });

    test('اختفاء دالة الادعاء بين الفحص والادعاء ⇒ مسار قديم', () async {
      final repo = FakeProfileRepository();
      final handles = _ClaimMissingHandleService();
      final slug = await ProfileSaveService(repo, handles).saveProfile(
        teacherId: _t1,
        typedHandle: 'ahmed.math',
        isPublic: true,
      );
      // تطبيع السلاج القديم ينزع النقطة (مرآة الويب).
      expect(slug, 'ahmedmath');
      expect(repo.profile!.slug, 'ahmedmath');
    });
  });

  group('FakeProfileRepository — الوهمي الحتمي', () {
    test('تفرد السلاج بين مدرّسين + إخفاء تقييم', () async {
      final fake = FakeProfileRepository();
      await fake.upsertProfile(
        _t1,
        const ProfileUpsertInput(slug: 'ahmed-math', isPublic: true),
      );
      expect(await fake.isSlugTakenByOther(_t2, 'ahmed-math'), isTrue);
      expect(await fake.isSlugTakenByOther(_t1, 'ahmed-math'), isFalse);
      await expectLater(
        fake.upsertProfile(
          _t2,
          const ProfileUpsertInput(slug: 'ahmed-math', isPublic: true),
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'profile_err_slug_taken',
          ),
        ),
      );
      fake.ratings.add(
        TeacherRating(
          id: 'r1',
          teacherId: _t1,
          studentId: 's1',
          reviewerKind: ProfileReviewerKind.guardian,
          stars: 4,
          isHidden: false,
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
      );
      await fake.setRatingHidden('r1', true);
      expect((await fake.myRatings(_t1)).single.isHidden, isTrue);
    });
  });

  group('Teacher.handle + تحمّل 0073', () {
    test('fromJson يقرأ handle ويسمح بغيابه', () {
      const row = {
        'id': 't1',
        'owner_user_id': 'u1',
        'display_name': 'أحمد',
        'avatar_url': null,
        'phone': null,
        'handle': 'ahmed.math',
        'created_at': '2026-01-01T00:00:00Z',
        'updated_at': '2026-01-01T00:00:00Z',
      };
      expect(Teacher.fromJson(row).handle, 'ahmed.math');
      final legacyRow = Map<String, dynamic>.of(row)..remove('handle');
      expect(Teacher.fromJson(legacyRow).handle, isNull);
    });

    test('listWorkspaces يقرأ handle عند وجود العمود', () async {
      final service = FakeSupabaseService();
      service.tables['teachers'] = [
        {
          'id': 't1',
          'owner_user_id': 'user-1',
          'display_name': 'أحمد',
          'avatar_url': null,
          'phone': null,
          'handle': 'ahmed.math',
          'created_at': '2026-01-01T00:00:00Z',
          'updated_at': '2026-01-01T00:00:00Z',
        },
      ];
      service.tables['teacher_members'] = [];
      final workspaces = await TeacherRepositoryImpl(service).listWorkspaces();
      expect(workspaces, hasLength(1));
      expect(workspaces.single.handle, 'ahmed.math');
    });

    test('غياب عمود handle ⇒ إعادة قراءة بالأعمدة القديمة', () async {
      final service = _NoHandleColumnService();
      service.tables['teachers'] = [
        {
          'id': 't1',
          'owner_user_id': 'user-1',
          'display_name': 'أحمد',
          'avatar_url': null,
          'phone': null,
          'created_at': '2026-01-01T00:00:00Z',
          'updated_at': '2026-01-01T00:00:00Z',
        },
      ];
      service.tables['teacher_members'] = [];
      final workspaces = await TeacherRepositoryImpl(service).listWorkspaces();
      expect(workspaces, hasLength(1));
      expect(workspaces.single.handle, isNull);
    });
  });
}
