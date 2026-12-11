import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geonutria_mobile/core/localization/app_localizations.dart';
import 'package:geonutria_mobile/core/localization/web_t.dart';
import 'package:geonutria_mobile/core/validation/validation_rules.dart';
import 'package:geonutria_mobile/core/network/api_client.dart';
import 'package:geonutria_mobile/core/storage/secure_session.dart';
import 'package:geonutria_mobile/core/error/app_exception.dart';
import 'package:geonutria_mobile/features/auth/bloc/auth_cubit.dart';
import 'package:geonutria_mobile/features/profile/ui/profile_screen.dart';
import 'package:geonutria_mobile/features/farm_context/farm_hierarchy_cubit.dart';
import 'package:geonutria_mobile/features/auth/data/auth_repository.dart';

class TestAuth extends AuthCubit {
  TestAuth(ApiClient api)
    : super(AuthRepository(api, SecureSession()), SecureSession());
  @override
  AuthState get state => const AuthState(userId: 7, aiCredits: 100);
}

class FormApi extends ApiClient {
  FormApi() : super(SecureSession());
  Completer<dynamic>? passwordResult;
  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async =>
      path == '/profile/'
      ? {
          'id': 7,
          'name': 'Tester',
          'email': 'test@example.test',
          'mobile': '201012345678',
          'has_password': true,
        }
      : [];
  @override
  Future<dynamic> post(
    String path, {
    Object? body,
    Map<String, dynamic>? query,
  }) {
    expect(path, '/profile/password');
    passwordResult = Completer<dynamic>();
    return passwordResult!.future;
  }
}

class TestHierarchy extends FarmHierarchyCubit {
  TestHierarchy(super.api, super.auth);
  @override
  FarmHierarchyState get state => const FarmHierarchyState(
    farms: [
      FarmItem(id: 1, name: 'Nile Farm'),
      FarmItem(id: 2, name: 'مزرعة النور'),
    ],
  );
}

Widget app(Widget child, String lang, ApiClient api, AuthCubit auth) =>
    RepositoryProvider.value(
      value: api,
      child: BlocProvider.value(
        value: auth,
        child: MaterialApp(
          locale: Locale(lang),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(body: TickerMode(enabled: false, child: child)),
        ),
      ),
    );

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await WebT.load();
  });
  assetsTests();
  for (final lang in ['en', 'ar']) {
    testWidgets(
      'Password form shows failure, preserves input, then shows success in $lang',
      (tester) async {
        FlutterSecureStorage.setMockInitialValues({});
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final api = FormApi();
        final auth = TestAuth(api);
        addTearDown(auth.close);
        final pwLabel = WebT.get('profile.updatePassword', lang: lang);
        final pwDone = lang == 'en' ? 'Password saved' : 'تم حفظ كلمة المرور';
        final pwRules = lang == 'en'
            ? 'Requirements: at least 8 characters with letters and numbers'
            : 'المتطلبات: 8 أحرف على الأقل وتحتوي حروفاً وأرقاماً';
        await tester.pumpWidget(app(const ProfileScreen(), lang, api, auth));
        await tester.pumpAndSettle();
        final button = find.widgetWithText(FilledButton, pwLabel);
        await tester.scrollUntilVisible(
          button,
          250,
          scrollable: find
              .descendant(
                of: find.byType(ListView).first,
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.pumpAndSettle();
        final secret = find.byWidgetPredicate(
          (w) => w is EditableText && w.obscureText,
        );
        expect(secret, findsNWidgets(2));
        final old = secret.at(0);
        final next = secret.at(1);

        // Client rule (ASCII letters + digits) blocks the request.
        await tester.enterText(old, 'current password');
        await tester.enterText(next, 'onlyletters');
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(api.passwordResult, isNull);
        expect(find.text(pwRules), findsWidgets);

        await tester.enterText(next, 'newpass12');
        await tester.tap(button);
        await tester.pump();
        expect(tester.widget<FilledButton>(button).onPressed, isNull);
        api.passwordResult!.completeError(
          const AppException('Incorrect old password'),
        );
        await tester.pumpAndSettle();
        expect(find.text('Incorrect old password'), findsWidgets);
        expect(tester.widget<EditableText>(next).controller.text, 'newpass12');
        await tester.tap(button);
        await tester.pump();
        api.passwordResult!.complete({'message': 'ok', 'token': 't'});
        await tester.pumpAndSettle();
        expect(find.text(pwDone), findsWidgets);
        expect(tester.widget<EditableText>(next).controller.text, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('Mobile input is sanitized and validated like the web in $lang', (
      tester,
    ) async {
      FlutterSecureStorage.setMockInitialValues({});
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = FormApi();
      final auth = TestAuth(api);
      addTearDown(auth.close);
      await tester.pumpWidget(app(const ProfileScreen(), lang, api, auth));
      await tester.pumpAndSettle();
      final mobile = find.byWidgetPredicate(
        (w) => w is TextField && w.keyboardType == TextInputType.phone,
      );
      expect(tester.widget<TextField>(mobile).controller!.text, '201012345678');
      await tester.enterText(mobile, '12ab');
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(mobile).controller!.text, '12');
      expect(find.text(validateMobile('12', lang: lang).message), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

class AssetsApi extends FormApi {
  final calls = <String>[];
  Object? createdFarm;
  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    calls.add('GET $path');
    if (path == '/assets/farms') {
      return [
        {'id': 3, 'farm_name': 'Nile Farm', 'address': 'Giza', 'total_area': 5.0, 'context': {}},
      ];
    }
    if (path == '/context/me') return {'default_farm_id': 3};
    if (path == '/assets/crops') {
      return [
        {'id': 9, 'crop_name': 'Wheat', 'planted_area': 2, 'crop_category': 'Cereal',
         'yield_capacity': 1.5, 'age': 1, 'health_status': 'Stress Detected'},
      ];
    }
    return super.get(path, query: query);
  }

  @override
  Future<dynamic> post(String path, {Object? body, Map<String, dynamic>? query}) async {
    expect(path, '/assets/farms');
    createdFarm = body;
    return {'id': 4};
  }
}

void assetsTests() {
  for (final lang in ['en', 'ar']) {
    testWidgets('Assets tab lists farms, crops and creates a farm in $lang', (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = AssetsApi();
      final auth = TestAuth(api);
      addTearDown(auth.close);
      await tester.pumpWidget(app(const ProfileScreen(), lang, api, auth));
      await tester.pumpAndSettle();
      await tester.tap(find.text(lang == 'en' ? 'Farms & assets' : 'المزارع والأصول'));
      await tester.pumpAndSettle();
      expect(find.text('Nile Farm'), findsOneWidget);
      expect(find.text('5 ${lang == 'en' ? 'feddan' : 'فدان'}'), findsOneWidget);
      await tester.tap(find.text('Nile Farm'));
      await tester.pumpAndSettle();
      expect(find.text('Wheat'), findsOneWidget);
      expect(
        find.textContaining(lang == 'en' ? 'Stress detected' : 'إجهاد'),
        findsOneWidget,
      );
      final name = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == (lang == 'en' ? 'Farm name' : 'اسم المزرعة'),
      );
      final address = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == (lang == 'en' ? 'Address' : 'العنوان'),
      );
      await tester.scrollUntilVisible(name, -200, scrollable: find.byType(Scrollable).last);
      await tester.enterText(name, 'New farm');
      await tester.enterText(address, 'Cairo');
      final add = find.widgetWithText(FilledButton, lang == 'en' ? 'Add farm' : 'إضافة المزرعة');
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(api.createdFarm, {
        'farm_name': 'New farm',
        'address': 'Cairo',
        'total_area': 0,
        'latitude': 30.0444,
        'longitude': 31.2357,
      });
      expect(tester.takeException(), isNull);
    });
  }
}
