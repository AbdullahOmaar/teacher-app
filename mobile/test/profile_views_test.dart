import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/plan/data/plan_repository.dart';
import 'package:mister/features/profile/data/handle_service.dart';
import 'package:mister/features/profile/data/profile_repository.dart';
import 'package:mister/features/profile/ui/profile_content_view.dart';
import 'package:mister/features/profile/ui/profile_manage_view.dart';
import 'package:mister/features/profile/ui/profile_posts_view.dart';
import 'package:mister/features/profile/ui/profile_ratings_view.dart';
import 'package:mister/features/students/data/fake_students_repository.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';
import 'profile_test_fakes.dart';

/// اختبارات F3-T5 — الويدجت: حالات شاشة الإدارة الأربع +
/// قوائم المنشورات/المحتوى/التقييمات + حالات الفراغ.
final _anchor = DateTime(2026, 11, 28, 18, 30);

List<Override> _overrides({
  ProfileRepository? profile,
  HandleService? handle,
  PlanRepository? plan,
  FakeTeacherRepository? teacher,
  FakeAuthGateway? auth,
}) =>
    [
      profileRepositoryProvider.overrideWithValue(
        profile ?? demoProfileRepository(),
      ),
      handleServiceProvider.overrideWithValue(handle ?? demoHandleService()),
      planRepositoryProvider.overrideWithValue(plan ?? FakePlanRepository()),
      teacherRepositoryProvider.overrideWithValue(
        teacher ?? FakeTeacherRepository(handle: 'me_tagryby'),
      ),
      authGatewayProvider.overrideWithValue(auth ?? FakeAuthGateway()),
      studentsRepositoryProvider.overrideWithValue(FakeStudentsRepository()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
      nowProvider.overrideWithValue(() => _anchor),
    ];

Widget _harness(Widget child, {List<Override>? overrides}) => ProviderScope(
      overrides: overrides ?? _overrides(),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: AppTheme.light(),
        home: Scaffold(body: child),
      ),
    );

void main() {
  setUpAll(() {
    FakeDatabase.nowFn = () => _anchor;
  });

  group('ProfileManageView', () {
    testWidgets('مستحق: الاسم + العنوان + الأقسام بلا بانر قفل',
        (tester) async {
      await tester.pumpWidget(_harness(const ProfileManageView()));
      await tester.pumpAndSettle();
      // الحالة المحمّلة بلا AppBar عادي: الهيدر SliverAppBar يعرض
      // اسم المدرّس والاسم العام بدل عنوان الشاشة.
      expect(find.text('مدرّس تجريبي'), findsWidgets);
      expect(find.textContaining('me_tagryby'), findsWidgets);
      // العنوان التعريفي مرتين: نص «لمحة» + حقل التحرير.
      expect(find.text('مدرس فيزياء ثانوي'), findsWidgets);
      expect(find.text('المنشورات'), findsOneWidget);
      expect(find.text('المحتوى (مقالات وكتب وكورسات)'), findsOneWidget);
      expect(find.text('التقييمات الواردة'), findsOneWidget);
      expect(find.text('حفظ'), findsOneWidget);
      expect(
        find.text('الصفحة الشخصية مقفولة على باقتك'),
        findsNothing,
      );
    });

    testWidgets('غير مستحق: بانر القفل ظاهر والنموذج شغال', (tester) async {
      await tester.pumpWidget(
        _harness(
          const ProfileManageView(),
          overrides: _overrides(
            plan: FakePlanRepository(personalPage: false),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('الصفحة الشخصية مقفولة على باقتك'),
        findsOneWidget,
      );
      expect(find.text('حفظ'), findsOneWidget);
    });

    testWidgets('سكيما غائبة: حالة «قريباً» المصممة بلا نموذج', (tester) async {
      await tester.pumpWidget(
        _harness(
          const ProfileManageView(),
          overrides: _overrides(
            profile: demoProfileRepository(schemaMissing: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('قريباً'), findsOneWidget);
      expect(find.text('حفظ'), findsNothing);
    });

    testWidgets('غير مالك: بطاقة المالك فقط بلا نموذج', (tester) async {
      await tester.pumpWidget(
        _harness(
          const ProfileManageView(),
          overrides: _overrides(
            teacher: FakeTeacherRepository(ownerUserId: 'someone-else'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('إدارة الصفحة للمالك فقط'), findsOneWidget);
      expect(find.text('حفظ'), findsNothing);
    });
  });

  group('ProfilePostsView', () {
    testWidgets('قائمة المنشورين + شارة منشور/مسودة', (tester) async {
      await tester.pumpWidget(_harness(const ProfilePostsView()));
      await tester.pumpAndSettle();
      expect(find.text('مراجعة الفيزياء للثانوية العامة'), findsOneWidget);
      expect(find.text('جدول المراجعات الأسبوعية'), findsOneWidget);
      expect(find.text('منشور'), findsWidgets);
      expect(find.text('مسودة'), findsWidgets);
      expect(find.byType(FloatingActionButton), findsOneWidget);
    });
  });

  group('ProfileContentView', () {
    testWidgets('فراغ: لا محتوى بعد', (tester) async {
      await tester.pumpWidget(_harness(const ProfileContentView()));
      await tester.pumpAndSettle();
      expect(
        find.text('لا محتوى بعد — ضيف مقال أو رابط كتاب أو كورس.'),
        findsOneWidget,
      );
    });

    testWidgets('عينة محتوى: المقال ظاهر بنصه', (tester) async {
      await tester.pumpWidget(
        _harness(
          const ProfileContentView(),
          overrides: _overrides(
            profile: demoProfileRepository(withSampleContent: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('كيف تذاكر الفيزياء بذكاء'), findsOneWidget);
    });
  });

  group('ProfileRatingsView', () {
    testWidgets('فراغ: لا تقييمات واردة بعد', (tester) async {
      await tester.pumpWidget(_harness(const ProfileRatingsView()));
      await tester.pumpAndSettle();
      expect(find.text('لا تقييمات واردة بعد.'), findsOneWidget);
    });

    testWidgets('عينة تقييم: 5 نجوم + زر إخفاء + تلميح', (tester) async {
      await tester.pumpWidget(
        _harness(
          const ProfileRatingsView(),
          overrides: _overrides(
            profile: demoProfileRepository(withSampleRatings: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.star), findsNWidgets(5));
      expect(find.textContaining('ولي أمر الطالب'), findsOneWidget);
      expect(find.textContaining('تقدر تخفي تقييم'), findsOneWidget);
    });
  });
}
