import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fightbet/core/constants/betting_settings.dart';
import 'package:fightbet/data/database/app_database.dart';
import 'package:fightbet/data/repositories/auth_repository.dart';
import 'package:fightbet/data/repositories/credit_repository.dart';
import 'package:fightbet/models/app_user.dart';
import 'package:fightbet/models/credit_movement.dart';
import 'package:fightbet/services/auth/auth_service.dart';
import 'package:fightbet/services/auth/password_hasher.dart';
import 'package:fightbet/services/betting/credit_exception.dart';
import 'package:fightbet/services/betting/credit_service.dart';

void main() {
  late Directory temporaryDirectory;
  late AppDatabase database;
  late AuthService authService;
  late CreditService creditService;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'fightbet_credits_test_',
    );
    database = AppDatabase(
      databasePath: path.join(temporaryDirectory.path, 'credits.sqlite'),
    );
    authService = AuthService(
      AuthRepository(database),
      passwordHasher: PasswordHasher(iterations: 1000),
    );
    creditService = CreditService(CreditRepository(database), authService);
  });

  tearDown(() async {
    await database.close();
    await temporaryDirectory.delete(recursive: true);
  });

  test('registration creates one persisted opening credit movement', () async {
    final user = await _register(authService);
    final wallet = await creditService.loadWallet(user.id);

    expect(wallet.balance, user.credits);
    expect(wallet.movements, hasLength(1));
    expect(wallet.movements.single.type, CreditMovementType.initialBalance);
    expect(wallet.movements.single.amount, user.credits);
    expect(wallet.movements.single.balanceAfter, user.credits);
  });

  test('balance and ledger persist after reopening SQLite', () async {
    final user = await _register(authService);
    await authService.login(
      email: user.email,
      password: 'senha-segura-123',
      rememberAccess: true,
    );
    await creditService.reserveBetCredits(
      userId: user.id,
      amount: 250,
      operationKey: 'bet-persistent:reserve',
    );
    await database.close();

    database = AppDatabase(
      databasePath: path.join(temporaryDirectory.path, 'credits.sqlite'),
    );
    authService = AuthService(
      AuthRepository(database),
      passwordHasher: PasswordHasher(iterations: 1000),
    );
    creditService = CreditService(CreditRepository(database), authService);

    final wallet = await creditService.loadWallet(user.id);
    expect(wallet.balance, user.credits - 250);
    expect(wallet.movements, hasLength(2));
    expect(wallet.movements.first.type, CreditMovementType.stakeReservation);
  });

  test('same operation key does not debit twice', () async {
    final user = await _register(authService);

    final first = await creditService.reserveBetCredits(
      userId: user.id,
      amount: 50,
      operationKey: 'bet-1:reserve',
    );
    final repeated = await creditService.reserveBetCredits(
      userId: user.id,
      amount: 50,
      operationKey: 'bet-1:reserve',
    );

    expect(first.balance, user.credits - 50);
    expect(repeated.balance, first.balance);
    expect(repeated.movements, hasLength(2));
  });

  test('returns and cancellation refunds create auditable entries', () async {
    final user = await _register(authService);
    await creditService.reserveBetCredits(
      userId: user.id,
      amount: 50,
      operationKey: 'bet-4:reserve',
    );
    await creditService.recordWinningReturn(
      userId: user.id,
      amount: 100,
      operationKey: 'bet-4:return',
    );
    final wallet = await creditService.refundCancelledBet(
      userId: user.id,
      amount: 25,
      operationKey: 'bet-5:refund',
    );

    expect(wallet.balance, user.credits - 50 + 100 + 25);
    expect(
      wallet.movements.map((movement) => movement.type),
      containsAll([
        CreditMovementType.stakeReservation,
        CreditMovementType.winningReturn,
        CreditMovementType.cancellationRefund,
      ]),
    );
  });

  test('operation key cannot be reused with a different amount', () async {
    final user = await _register(authService);
    await creditService.reserveBetCredits(
      userId: user.id,
      amount: 50,
      operationKey: 'bet-2:reserve',
    );

    await expectLater(
      creditService.reserveBetCredits(
        userId: user.id,
        amount: 60,
        operationKey: 'bet-2:reserve',
      ),
      throwsA(
        isA<CreditException>().having(
          (error) => error.failure,
          'failure',
          CreditFailure.idempotencyConflict,
        ),
      ),
    );
    expect(
      (await creditService.loadWallet(user.id)).balance,
      user.credits - 50,
    );
  });

  test(
    'insufficient balance leaves the balance and ledger unchanged',
    () async {
      final configuredAuth = AuthService(
        AuthRepository(database),
        passwordHasher: PasswordHasher(iterations: 1000),
        initialSimulatedCredits: 100,
      );
      final user = await _register(configuredAuth);
      final configuredCredits = CreditService(
        CreditRepository(database),
        configuredAuth,
      );

      await expectLater(
        configuredCredits.reserveBetCredits(
          userId: user.id,
          amount: 101,
          operationKey: 'bet-3:reserve',
        ),
        throwsA(
          isA<CreditException>().having(
            (error) => error.failure,
            'failure',
            CreditFailure.insufficientBalance,
          ),
        ),
      );

      final wallet = await configuredCredits.loadWallet(user.id);
      expect(wallet.balance, 100);
      expect(wallet.movements, hasLength(1));
    },
  );

  test('configured stake limits reject values outside 10 to 500 credits', () {
    expect(
      () => creditService.validateBetStake(
        BettingSettings.minimumStakeCredits - 1,
      ),
      throwsA(
        isA<CreditException>().having(
          (error) => error.failure,
          'failure',
          CreditFailure.belowMinimum,
        ),
      ),
    );
    expect(
      () => creditService.validateBetStake(
        BettingSettings.maximumStakeCredits + 1,
      ),
      throwsA(
        isA<CreditException>().having(
          (error) => error.failure,
          'failure',
          CreditFailure.aboveMaximum,
        ),
      ),
    );
    expect(
      () => creditService.validateBetStake(BettingSettings.minimumStakeCredits),
      returnsNormally,
    );
    expect(
      () => creditService.validateBetStake(BettingSettings.maximumStakeCredits),
      returnsNormally,
    );
  });

  test(
    'unauthenticated session cannot access or create a wallet movement',
    () async {
      await expectLater(
        creditService.loadWallet(1),
        throwsA(
          isA<CreditException>().having(
            (error) => error.failure,
            'failure',
            CreditFailure.unauthenticated,
          ),
        ),
      );
      await expectLater(
        creditService.reserveBetCredits(
          userId: 1,
          amount: 10,
          operationKey: 'unauthenticated-bet',
        ),
        throwsA(isA<CreditException>()),
      );
      final db = await database.database;
      expect(await db.query('credit_movements'), isEmpty);
    },
  );

  test('active session cannot access another user wallet', () async {
    final user = await _register(authService);

    await expectLater(
      creditService.loadWallet(user.id + 1),
      throwsA(
        isA<CreditException>().having(
          (error) => error.failure,
          'failure',
          CreditFailure.unauthenticated,
        ),
      ),
    );
    await expectLater(
      creditService.reserveBetCredits(
        userId: user.id + 1,
        amount: 10,
        operationKey: 'foreign-bet',
      ),
      throwsA(
        isA<CreditException>().having(
          (error) => error.failure,
          'failure',
          CreditFailure.unauthenticated,
        ),
      ),
    );
    expect((await creditService.loadWallet(user.id)).movements, hasLength(1));
  });

  test('inactive account cannot read or change its wallet', () async {
    final user = await _register(authService);
    final db = await database.database;
    await db.update(
      'users',
      {'is_active': 0},
      where: 'id = ?',
      whereArgs: [user.id],
    );

    await expectLater(
      creditService.loadWallet(user.id),
      throwsA(
        isA<CreditException>().having(
          (error) => error.failure,
          'failure',
          CreditFailure.inactiveAccount,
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
