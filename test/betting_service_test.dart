import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fightbet/core/constants/betting_settings.dart';
import 'package:fightbet/data/database/app_database.dart';
import 'package:fightbet/data/repositories/auth_repository.dart';
import 'package:fightbet/data/repositories/bet_repository.dart';
import 'package:fightbet/data/repositories/credit_repository.dart';
import 'package:fightbet/models/app_user.dart';
import 'package:fightbet/models/bet_market.dart';
import 'package:fightbet/models/bet_record.dart';
import 'package:fightbet/models/user_role.dart';
import 'package:fightbet/services/auth/auth_service.dart';
import 'package:fightbet/services/auth/password_hasher.dart';
import 'package:fightbet/services/betting/betting_exception.dart';
import 'package:fightbet/services/betting/betting_service.dart';
import 'package:fightbet/services/betting/credit_service.dart';

void main() {
  late Directory temporaryDirectory;
  late AppDatabase database;
  late AuthService authService;
  late CreditRepository creditRepository;
  late CreditService creditService;
  late BettingService bettingService;
  late AppUser user;
  late int fightId;
  late BetMarket market;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'fightbet_betting_test_',
    );
    database = AppDatabase(
      databasePath: path.join(temporaryDirectory.path, 'betting.sqlite'),
    );
    final authRepository = AuthRepository(database);
    creditRepository = CreditRepository(database);
    authService = AuthService(
      authRepository,
      passwordHasher: PasswordHasher(iterations: 1000),
      initialSimulatedCredits: 100,
    );
    creditService = CreditService(creditRepository, authService);
    bettingService = BettingService(
      BetRepository(database, creditRepository),
      authService,
      creditService,
    );
    user = await _register(authService);
    fightId = await _createFight(database);
    market = await _createMarket(database, user, bettingService, fightId);
  });

  tearDown(() async {
    await database.close();
    await temporaryDirectory.delete(recursive: true);
  });

  test(
    'market options and manual odds are persisted for public reading',
    () async {
      final markets = await bettingService.marketsForFight(fightId);

      expect(markets, hasLength(1));
      expect(markets.single.type, BetMarketType.fightWinner);
      expect(markets.single.status, BetMarketStatus.open);
      expect(markets.single.options.map((option) => option.label), [
        'Fighter A',
        'Fighter B',
      ]);
      expect(markets.single.options.first.odds, 1.8);
    },
  );

  test('bet stores odds snapshot and debits wallet atomically', () async {
    final option = market.options.first;

    final bet = await bettingService.placeBet(
      userId: user.id,
      fightId: fightId,
      marketId: market.id,
      optionId: option.id,
      stakeCredits: 25,
    );
    final wallet = await creditService.loadWallet(user.id);
    final movements = await (await database.database).query(
      'credit_movements',
      where: 'user_id = ?',
      whereArgs: [user.id],
      orderBy: 'id ASC',
    );

    expect(bet.status, BetStatus.pending);
    expect(bet.odds, 1.8);
    expect(bet.estimatedReturn, 45);
    expect(bet.fightLabel, 'Fighter A x Fighter B');
    expect(wallet.balance, 75);
    expect(movements, hasLength(2));
    expect(movements.last['type'], 'stake_reservation');
  });

  test(
    'repeating the same confirmation returns the existing bet once',
    () async {
      final option = market.options.first;
      final first = await bettingService.placeBet(
        userId: user.id,
        fightId: fightId,
        marketId: market.id,
        optionId: option.id,
        stakeCredits: 25,
      );
      final retry = await bettingService.placeBet(
        userId: user.id,
        fightId: fightId,
        marketId: market.id,
        optionId: option.id,
        stakeCredits: 25,
      );

      expect(retry.id, first.id);
      expect((await creditService.loadWallet(user.id)).balance, 75);
      expect(
        await (await database.database).query(
          'bets',
          where: 'user_id = ?',
          whereArgs: [user.id],
        ),
        hasLength(1),
      );
    },
  );

  test('same user cannot place another bet in the same market', () async {
    await bettingService.placeBet(
      userId: user.id,
      fightId: fightId,
      marketId: market.id,
      optionId: market.options.first.id,
      stakeCredits: 25,
    );

    await expectLater(
      bettingService.placeBet(
        userId: user.id,
        fightId: fightId,
        marketId: market.id,
        optionId: market.options.last.id,
        stakeCredits: 30,
      ),
      throwsA(
        isA<BettingException>().having(
          (error) => error.failure,
          'failure',
          BettingFailure.duplicateBet,
        ),
      ),
    );
    expect((await creditService.loadWallet(user.id)).balance, 75);
  });

  test('insufficient balance reports current available credits', () async {
    await expectLater(
      bettingService.placeBet(
        userId: user.id,
        fightId: fightId,
        marketId: market.id,
        optionId: market.options.first.id,
        stakeCredits: 101,
      ),
      throwsA(
        isA<BettingException>()
            .having(
              (error) => error.failure,
              'failure',
              BettingFailure.insufficientBalance,
            )
            .having((error) => error.availableBalance, 'availableBalance', 100),
      ),
    );
    expect((await creditService.loadWallet(user.id)).balance, 100);
    expect(await (await database.database).query('bets'), isEmpty);
  });

  test('minimum and maximum stake limits are enforced', () async {
    await expectLater(
      bettingService.placeBet(
        userId: user.id,
        fightId: fightId,
        marketId: market.id,
        optionId: market.options.first.id,
        stakeCredits: BettingSettings.minimumStakeCredits - 1,
      ),
      throwsA(
        isA<BettingException>().having(
          (error) => error.failure,
          'failure',
          BettingFailure.stakeBelowMinimum,
        ),
      ),
    );
    await expectLater(
      bettingService.placeBet(
        userId: user.id,
        fightId: fightId,
        marketId: market.id,
        optionId: market.options.first.id,
        stakeCredits: BettingSettings.maximumStakeCredits + 1,
      ),
      throwsA(
        isA<BettingException>().having(
          (error) => error.failure,
          'failure',
          BettingFailure.stakeAboveMaximum,
        ),
      ),
    );
    final bet = await bettingService.placeBet(
      userId: user.id,
      fightId: fightId,
      marketId: market.id,
      optionId: market.options.first.id,
      stakeCredits: BettingSettings.minimumStakeCredits,
    );
    expect(bet.stakeCredits, BettingSettings.minimumStakeCredits);
  });

  test('closed markets and fights that have started reject new bets', () async {
    await _setRole(database, user.id, UserRole.admin);
    await bettingService.setMarketOpen(marketId: market.id, isOpen: false);
    await _setRole(database, user.id, UserRole.user);

    await expectLater(
      bettingService.placeBet(
        userId: user.id,
        fightId: fightId,
        marketId: market.id,
        optionId: market.options.first.id,
        stakeCredits: 10,
      ),
      throwsA(
        isA<BettingException>().having(
          (error) => error.failure,
          'failure',
          BettingFailure.marketClosed,
        ),
      ),
    );

    await _setRole(database, user.id, UserRole.admin);
    await bettingService.setMarketOpen(marketId: market.id, isOpen: true);
    await _setRole(database, user.id, UserRole.user);
    final db = await database.database;
    await db.update(
      'mma_fights',
      {'starts_at': DateTime.utc(2020).toIso8601String()},
      where: 'id = ?',
      whereArgs: [fightId],
    );

    await expectLater(
      bettingService.placeBet(
        userId: user.id,
        fightId: fightId,
        marketId: market.id,
        optionId: market.options.first.id,
        stakeCredits: 10,
      ),
      throwsA(
        isA<BettingException>().having(
          (error) => error.failure,
          'failure',
          BettingFailure.fightStarted,
        ),
      ),
    );
    expect((await creditService.loadWallet(user.id)).balance, 100);
  });

  test('unknown fight start time is treated as unavailable', () async {
    final db = await database.database;
    await db.update(
      'mma_fights',
      {'starts_at': null},
      where: 'id = ?',
      whereArgs: [fightId],
    );

    await expectLater(
      bettingService.placeBet(
        userId: user.id,
        fightId: fightId,
        marketId: market.id,
        optionId: market.options.first.id,
        stakeCredits: 10,
      ),
      throwsA(
        isA<BettingException>().having(
          (error) => error.failure,
          'failure',
          BettingFailure.fightStartUnavailable,
        ),
      ),
    );
  });

  test('missing odds prevent a selection from being confirmed', () async {
    await _setRole(database, user.id, UserRole.admin);
    final noOddsMarket = await bettingService.saveMarket(
      BetMarketDraft(
        fightId: fightId,
        type: BetMarketType.victoryMethod,
        title: 'Método de vitória',
        status: BetMarketStatus.open,
        options: const [
          BetMarketOptionDraft(label: 'KO/TKO'),
          BetMarketOptionDraft(label: 'Finalização'),
        ],
      ),
    );
    await _setRole(database, user.id, UserRole.user);

    await expectLater(
      bettingService.placeBet(
        userId: user.id,
        fightId: fightId,
        marketId: noOddsMarket.id,
        optionId: noOddsMarket.options.first.id,
        stakeCredits: 10,
      ),
      throwsA(
        isA<BettingException>().having(
          (error) => error.failure,
          'failure',
          BettingFailure.oddsUnavailable,
        ),
      ),
    );
  });

  test(
    'admin authorization and market editing restrictions are enforced',
    () async {
      await expectLater(
        bettingService.saveMarket(
          BetMarketDraft(
            fightId: fightId,
            type: BetMarketType.victoryMethod,
            title: 'Método',
            status: BetMarketStatus.open,
            options: const [
              BetMarketOptionDraft(label: 'KO'),
              BetMarketOptionDraft(label: 'Finalização'),
            ],
          ),
        ),
        throwsA(
          isA<BettingException>().having(
            (error) => error.failure,
            'failure',
            BettingFailure.adminRequired,
          ),
        ),
      );

      await bettingService.placeBet(
        userId: user.id,
        fightId: fightId,
        marketId: market.id,
        optionId: market.options.first.id,
        stakeCredits: 10,
      );
      await _setRole(database, user.id, UserRole.admin);

      await expectLater(
        bettingService.saveMarket(
          BetMarketDraft(
            id: market.id,
            fightId: fightId,
            type: market.type,
            title: 'Mercado editado',
            status: BetMarketStatus.closed,
            options: const [
              BetMarketOptionDraft(label: 'Novo A', odds: 2),
              BetMarketOptionDraft(label: 'Novo B', odds: 2),
            ],
          ),
        ),
        throwsA(
          isA<BettingException>().having(
            (error) => error.failure,
            'failure',
            BettingFailure.marketHasBets,
          ),
        ),
      );
      await bettingService.setMarketOpen(marketId: market.id, isOpen: false);
    },
  );

  test('bet insert failure rolls back both debit and ledger entry', () async {
    final db = await database.database;
    await db.execute('''
      CREATE TRIGGER reject_bet_insert
      BEFORE INSERT ON bets
      BEGIN
        SELECT RAISE(ABORT, 'simulated local insert failure');
      END
    ''');

    await expectLater(
      bettingService.placeBet(
        userId: user.id,
        fightId: fightId,
        marketId: market.id,
        optionId: market.options.first.id,
        stakeCredits: 25,
      ),
      throwsA(
        isA<BettingException>().having(
          (error) => error.failure,
          'failure',
          BettingFailure.storageUnavailable,
        ),
      ),
    );
    expect((await creditService.loadWallet(user.id)).balance, 100);
    expect(
      await db.query(
        'credit_movements',
        where: 'user_id = ?',
        whereArgs: [user.id],
      ),
      hasLength(1),
    );
    expect(await db.query('bets'), isEmpty);

    await db.execute('DROP TRIGGER reject_bet_insert');
    final retry = await bettingService.placeBet(
      userId: user.id,
      fightId: fightId,
      marketId: market.id,
      optionId: market.options.first.id,
      stakeCredits: 25,
    );
    expect(retry.stakeCredits, 25);
    expect((await creditService.loadWallet(user.id)).balance, 75);
  });

  test('authenticated user history can be filtered by status', () async {
    await bettingService.placeBet(
      userId: user.id,
      fightId: fightId,
      marketId: market.id,
      optionId: market.options.first.id,
      stakeCredits: 10,
    );

    expect(await bettingService.betsForUser(user.id), hasLength(1));
    expect(
      await bettingService.betsForUser(user.id, status: BetStatus.pending),
      hasLength(1),
    );
    expect(
      await bettingService.betsForUser(user.id, status: BetStatus.winner),
      isEmpty,
    );
  });

  test('unauthenticated session cannot place bets or read history', () async {
    await authService.logout();

    await expectLater(
      bettingService.placeBet(
        userId: user.id,
        fightId: fightId,
        marketId: market.id,
        optionId: market.options.first.id,
        stakeCredits: 10,
      ),
      throwsA(
        isA<BettingException>().having(
          (error) => error.failure,
          'failure',
          BettingFailure.unauthenticated,
        ),
      ),
    );
    await expectLater(
      bettingService.betsForUser(user.id),
      throwsA(
        isA<BettingException>().having(
          (error) => error.failure,
          'failure',
          BettingFailure.unauthenticated,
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

Future<int> _createFight(AppDatabase database) async {
  final db = await database.database;
  final now = DateTime.now().toUtc().toIso8601String();
  final startsAt = DateTime.utc(2099).toIso8601String();
  final eventId = await db.insert('mma_events', {
    'source': 'manual',
    'name': 'Test Card',
    'organization': 'UFC',
    'starts_at': startsAt,
    'status': 'scheduled',
    'created_at': now,
    'updated_at': now,
  });
  final fighterAId = await db.insert('mma_fighters', {
    'source': 'manual',
    'name': 'Fighter A',
    'created_at': now,
    'updated_at': now,
  });
  final fighterBId = await db.insert('mma_fighters', {
    'source': 'manual',
    'name': 'Fighter B',
    'created_at': now,
    'updated_at': now,
  });
  return db.insert('mma_fights', {
    'source': 'manual',
    'event_id': eventId,
    'fighter_a_id': fighterAId,
    'fighter_b_id': fighterBId,
    'starts_at': startsAt,
    'status': 'scheduled',
    'created_at': now,
    'updated_at': now,
  });
}

Future<BetMarket> _createMarket(
  AppDatabase database,
  AppUser user,
  BettingService bettingService,
  int fightId,
) async {
  await _setRole(database, user.id, UserRole.admin);
  final market = await bettingService.saveMarket(
    BetMarketDraft(
      fightId: fightId,
      type: BetMarketType.fightWinner,
      title: 'Vencedor da luta',
      status: BetMarketStatus.open,
      options: const [
        BetMarketOptionDraft(label: 'Fighter A', odds: 1.8),
        BetMarketOptionDraft(label: 'Fighter B', odds: 2.1),
      ],
    ),
  );
  await _setRole(database, user.id, UserRole.user);
  return market;
}

Future<void> _setRole(AppDatabase database, int userId, UserRole role) async {
  final db = await database.database;
  await db.update(
    'users',
    {'role': role.databaseValue},
    where: 'id = ?',
    whereArgs: [userId],
  );
}
