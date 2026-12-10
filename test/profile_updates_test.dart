import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geonutria_mobile/core/error/app_exception.dart';
import 'package:geonutria_mobile/core/network/api_client.dart';
import 'package:geonutria_mobile/core/storage/secure_session.dart';
import 'package:geonutria_mobile/features/profile/bloc/profile_cubit.dart';
import 'package:geonutria_mobile/features/profile/data/profile_repository.dart';
import 'package:geonutria_mobile/features/auth/bloc/auth_cubit.dart';
import 'package:geonutria_mobile/features/auth/data/auth_repository.dart';

class TestAuth extends AuthCubit {
  TestAuth(ApiClient api)
    : super(AuthRepository(api, SecureSession()), SecureSession());
  @override
  AuthState get state => const AuthState(userId: 7, aiCredits: 100);
}

class ProfileApi extends ApiClient {
  ProfileApi({this.hasPassword = true}) : super(SecureSession());
  final bool hasPassword;
  bool fail = false;
  Object? passwordBody;
  Object? updateBody;

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    if (path == '/profile/') {
      return {'id': 7, 'name': 'Tester', 'mobile': '0000', 'has_password': hasPassword};
    }
    if (path == '/profile/team') throw const AppException('boom');
    return [];
  }

  @override
  Future<dynamic> post(String path, {Object? body, Map<String, dynamic>? query}) async {
    expect(path, '/profile/password');
    passwordBody = body;
    if (fail) throw const AppException('Incorrect old password');
    return {'message': 'Password changed successfully', 'token': 'fresh-token'};
  }

  @override
  Future<dynamic> put(String path, {Object? body, Map<String, dynamic>? query}) async {
    expect(path, '/profile/update');
    updateBody = body;
    return {
      'message': 'Profile updated successfully',
      'profile': {'id': 7, 'name': 'New Name', 'picture': '/static/avatars/a.png'},
    };
  }
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('Team errors become an empty list and the profile still loads', () async {
    final api = ProfileApi();
    final auth = TestAuth(api);
    final cubit = ProfileCubit(ProfileRepository(api), auth);
    await cubit.fetchProfileData();
    expect(cubit.state.loading, isFalse);
    expect(cubit.state.profile!.name, 'Tester');
    expect(cubit.state.team, isEmpty);
    await cubit.close();
    await auth.close();
  });

  test('Password change sends old + new and stores the fresh token', () async {
    final api = ProfileApi();
    final auth = TestAuth(api);
    final session = SecureSession();
    final cubit = ProfileCubit(ProfileRepository(api), auth, session: session);
    await cubit.fetchProfileData();
    await cubit.changePassword(oldPassword: ' old ', newPassword: 'newpass12');
    expect(api.passwordBody, {'old_password': ' old ', 'new_password': 'newpass12'});
    expect(session.tokenSync, 'fresh-token');

    api.fail = true;
    await expectLater(
      cubit.changePassword(oldPassword: 'wrong', newPassword: 'newpass12'),
      throwsA(isA<AppException>().having((e) => e.message, 'message', 'Incorrect old password')),
    );
    await cubit.close();
    await auth.close();
  });

  test('Accounts without a password send only new_password', () async {
    final api = ProfileApi(hasPassword: false);
    final auth = TestAuth(api);
    final cubit = ProfileCubit(ProfileRepository(api), auth);
    await cubit.fetchProfileData();
    await cubit.changePassword(newPassword: 'newpass12');
    expect(api.passwordBody, {'new_password': 'newpass12'});
    expect(cubit.state.profile!.hasPassword, isTrue);
    await cubit.close();
    await auth.close();
  });

  test('Saving the profile sends the web body and keeps the returned profile', () async {
    final api = ProfileApi();
    final auth = TestAuth(api);
    final cubit = ProfileCubit(ProfileRepository(api), auth);
    final body = {
      'given_name': 'New',
      'family_name': 'Name',
      'mobile': '',
      'date_of_birth': null,
      'sex': 'Other',
      'address': '',
      'company_name': '',
      'user_type': 'Individual',
    };
    await cubit.saveProfile(body);
    expect(api.updateBody, body);
    expect(cubit.state.profile!.name, 'New Name');
    expect(cubit.state.profile!.picture, '/static/avatars/a.png');
    await cubit.close();
    await auth.close();
  });
}
