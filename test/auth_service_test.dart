import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fightbet/core/constants/auth_settings.dart';
import 'package:fightbet/data/database/app_database.dart';
import 'package:fightbet/data/repositories/auth_repository.dart';
import 'package:fightbet/models/app_user.dart';
import 'package:fightbet/models/user_role.dart';
import 'package:fightbet/services/auth/auth_exception.dart';
import 'package:fightbet/services/auth/auth_service.dart';
import 'package:fightbet/services/auth/password_hasher.dart';

void main() {
  late Directory temporaryDirectory;
  late AppDatabase database;
  late AuthRepository repository;
  late AuthService authService;
  late PasswordHasher testHasher;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'fightbet_auth_test_',
    );
    database = AppDatabase(
      databasePath: path.join(temporaryDirectory.path, 'auth.sqlite'),
    );
    repository = AuthRepository(database);
    testHasher = PasswordHasher(iterations: 1000);
    authService = AuthService(repository, passwordHasher: testHasher);
  });

  tearDown(() async {
    await database.close();
    await temporaryDirectory.delete(recursive: true);
  });

  test(
    'registration stores a salted hash and grants configured fake credits',
    () async {
      final user = await authService.register(
        name: ' Ana Silva ',
        email: 'ANA@example.com',
        password: 'senha-segura-123',
        confirmPassword: 'senha-segura-123',
      );

      expect(user.name, 'Ana Silva');
      expect(user.email, 'ana@example.com');
      expect(user.role, UserRole.user);
      expect(user.credits, AuthSettings.initialSimulatedCredits);

      final credentials = await repository.credentialsForEmail(user.email);
      expect(credentials, isNotNull);
      expect(credentials!.passwordHash, isNot('senha-segura-123'));
      expect(credentials.passwordSalt, isNotEmpty);
      expect(credentials.passwordHash, isNotEmpty);
      expect(
        await testHasher.verify(
          password: 'senha-segura-123',
          expectedHash: credentials.passwordHash,
          salt: credentials.passwordSalt,
          iterations: credentials.iterations,
        ),
        isTrue,
      );
      final sessionRows = await (await database.database).query('auth_session');
      expect(sessionRows, isEmpty);
      expect((await authService.restoreSession())?.id, user.id);
    },
  );

  test(
    'remembered login survives reopening the local SQLite database',
    () async {
      final user = await _register(authService);
      await authService.login(
        email: user.email,
        password: 'senha-segura-123',
        rememberAccess: true,
      );
      await database.close();

      database = AppDatabase(
        databasePath: path.join(temporaryDirectory.path, 'auth.sqlite'),
      );
      repository = AuthRepository(database);
      authService = AuthService(repository, passwordHasher: testHasher);

      expect((await authService.restoreSession())?.id, user.id);
    },
  );

  test(
    'unremembered login is active only in the current service session',
    () async {
      final user = await _register(authService);
      await authService.login(
        email: user.email,
        password: 'senha-segura-123',
        rememberAccess: false,
      );

      expect((await authService.restoreSession())?.id, user.id);
      expect(await (await database.database).query('auth_session'), isEmpty);
      await database.close();

      database = AppDatabase(
        databasePath: path.join(temporaryDirectory.path, 'auth.sqlite'),
      );
      authService = AuthService(
        AuthRepository(database),
        passwordHasher: testHasher,
      );

      expect(await authService.restoreSession(), isNull);
    },
  );

  test('logout removes the persisted session', () async {
    final user = await _register(authService);
    await authService.login(email: user.email, password: 'senha-segura-123');

    await authService.logout();

    expect(await authService.restoreSession(), isNull);
    expect(await (await database.database).query('auth_session'), isEmpty);
  });

  test(
    'duplicate email and invalid credentials return explicit failures',
    () async {
      await _register(authService);

      await expectLater(
        authService.register(
          name: 'Outra Pessoa',
          email: 'fighter@example.com',
          password: 'senha-segura-123',
          confirmPassword: 'senha-segura-123',
        ),
        throwsA(
          isA<AuthException>().having(
            (error) => error.failure,
            'failure',
            AuthFailure.duplicateEmail,
          ),
        ),
      );
      await expectLater(
        authService.login(
          email: 'fighter@example.com',
          password: 'senha-incorreta',
        ),
        throwsA(
          isA<AuthException>().having(
            (error) => error.failure,
            'failure',
            AuthFailure.invalidCredentials,
          ),
        ),
      );
    },
  );

  test('inactive accounts cannot restore a session or log in', () async {
    final user = await _register(authService);
    final db = await database.database;
    await db.update(
      'users',
      {'is_active': 0},
      where: 'id = ?',
      whereArgs: [user.id],
    );

    await expectLater(
      authService.restoreSession(),
      throwsA(
        isA<AuthException>().having(
          (error) => error.failure,
          'failure',
          AuthFailure.inactiveAccount,
        ),
      ),
    );
    expect(await authService.restoreSession(), isNull);
    await expectLater(
      authService.login(email: user.email, password: 'senha-segura-123'),
      throwsA(
        isA<AuthException>().having(
          (error) => error.failure,
          'failure',
          AuthFailure.inactiveAccount,
        ),
      ),
    );
  });

  test('initial simulated credit balance is configurable', () async {
    final configuredService = AuthService(
      repository,
      passwordHasher: testHasher,
      initialSimulatedCredits: 375,
    );

    final user = await configuredService.register(
      name: 'Fighter',
      email: 'configured@example.com',
      password: 'senha-segura-123',
      confirmPassword: 'senha-segura-123',
    );

    expect(user.credits, 375);
  });

  test('admin service gate requires an active admin role', () async {
    final user = await _register(authService);

    await expectLater(
      authService.requireAdmin(),
      throwsA(
        isA<AuthException>().having(
          (error) => error.failure,
          'failure',
          AuthFailure.adminRequired,
        ),
      ),
    );

    final db = await database.database;
    await db.update(
      'users',
      {'role': UserRole.admin.databaseValue},
      where: 'id = ?',
      whereArgs: [user.id],
    );
    expect((await authService.requireAdmin()).role, UserRole.admin);

    await db.update(
      'users',
      {'is_active': 0},
      where: 'id = ?',
      whereArgs: [user.id],
    );
    await expectLater(
      authService.requireAdmin(),
      throwsA(
        isA<AuthException>().having(
          (error) => error.failure,
          'failure',
          AuthFailure.inactiveAccount,
        ),
      ),
    );
  });

  test('unauthenticated access has no account or active session', () async {
    expect(await authService.restoreSession(), isNull);

    await expectLater(
      authService.requireAdmin(),
      throwsA(
        isA<AuthException>().having(
          (error) => error.failure,
          'failure',
          AuthFailure.adminRequired,
        ),
      ),
    );
  });
}

Future<AppUser> _register(AuthService authService) {
  return authService.register(
    name: 'Fighter',
    email: 'fighter@example.com',
    password: 'senha-segura-123',
    confirmPassword: 'senha-segura-123',
  );
}
