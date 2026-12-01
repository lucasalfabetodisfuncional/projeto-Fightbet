import 'package:fightbet/data/database/app_database.dart';
import 'package:fightbet/data/repositories/auth_repository.dart';
import 'package:fightbet/models/app_user.dart';
import 'package:fightbet/services/auth/auth_service.dart';
import 'package:fightbet/services/auth/password_hasher.dart';

class FakeAuthService extends AuthService {
  FakeAuthService()
    : super(
        AuthRepository(AppDatabase()),
        passwordHasher: PasswordHasher(iterations: 1),
      );

  AppUser? activeUser;
  bool logoutCalled = false;
  bool? lastRememberAccess;

  @override
  Future<AppUser?> restoreSession() async => activeUser;

  @override
  Future<AppUser> login({
    required String email,
    required String password,
    bool rememberAccess = true,
  }) async {
    lastRememberAccess = rememberAccess;
    final user = activeUser;
    if (user == null) {
      throw StateError('The test must provide an active user.');
    }
    return user;
  }

  @override
  Future<void> logout() async {
    logoutCalled = true;
    activeUser = null;
  }
}
