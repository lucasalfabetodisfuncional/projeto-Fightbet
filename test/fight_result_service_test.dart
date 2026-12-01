import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fightbet/data/database/app_database.dart';
import 'package:fightbet/data/repositories/auth_repository.dart';
import 'package:fightbet/data/repositories/bet_repository.dart';
import 'package:fightbet/data/repositories/credit_repository.dart';
import 'package:fightbet/data/repositories/fight_result_repository.dart';
import 'package:fightbet/data/repositories/mma_repository.dart';
import 'package:fightbet/models/app_user.dart';
import 'package:fightbet/models/bet_market.dart';
import 'package:fightbet/models/bet_record.dart';
import 'package:fightbet/models/fight_result.dart';
import 'package:fightbet/models/user_role.dart';
import 'package:fightbet/services/auth/auth_service.dart';
import 'package:fightbet/services/auth/password_hasher.dart';
import 'package:fightbet/services/betting/betting_exception.dart';
import 'package:fightbet/services/betting/betting_service.dart';
import 'package:fightbet/services/betting/credit_service.dart';
import 'package:fightbet/services/betting/fight_result_exception.dart';
import 'package:fightbet/services/betting/fight_result_service.dart';

void main() {
  late Directory temporaryDirectory;
  late AppDatabase database;
  late AuthService authService;
  late CreditRepository creditRepository;
  late CreditService creditService;
  late BettingService bettingService;
  late FightResultService resultService;
  late AppUser user;
  late int fightId;
  late int fighterAId;
  late int fighterBId;
  late BetMarket market;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'fightbet_result_test_',
    );
    database = AppDatabase(
      databasePath: path.join(temporaryDirectory.path, 'results.sqlite'),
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
    resultService = FightResultService(
      FightResultRepository(database, creditRepository),
      authService,
      creditService,
    );
    user = await _register(authService, 'fighter@example.com');
    final db = await database.database;
    await db.update(
      'users',
      {'role': UserRole.admin.databaseValue},
      where: 'id = ?',
      whereArgs: [user.id],
    );
    final fixture = await _createFight(database);
    fightId = fixture.fightId;
    fighterAId = fixture.fighterAId;
    fighterBId = fixture.fighterBId;
    market = await bettingService.saveMarket(
      BetMarketDraft(
        fightId: fightId,
        type: BetMarketType.fightWinner,
        title: 'Vencedor',
        status: BetMarketStatus.open,
        options: const [
          BetMarketOptionDraft(label: 'Fighter A', odds: 1.8),
          BetMarketOptionDraft(label: 'Fighter B', odds: 2.1),
        ],
      ),
    );
    await _setRole(database, user.id, UserRole.user);
  });

  tearDown(() async {
    await database.close();
    await temporaryDirectory.delete(recursive: true);
  });

  test('winner is credited and loser remains debited exactly once', () async {
    final winnerBet = await _placeBet(
      bettingService,
      user.id,
      market,
      market.options.first,
    );
    final otherUser = await _register(authService, 'other@example.com');
    final loserBet = await _placeBet(
      bettingService,
      otherUser.id,
      market,
      market.options.last,
    );

    await _makeAdminAndLogin(database, authService, user);
    final draft = FightResultDraft(
      fightId: fightId,
      status: FightResultStatus.completed,
      winnerId: fighterAId,
      method: 'KO/TKO',
      round: 2,
      durationSeconds: 240,
      winningOptionsByMarketId: {market.id: market.options.first.id},
    );

    final first = await resultService.recordResult(draft);
    expect(first.processedBets, 2);
    expect(first.winningBets, 1);
    expect(first.losingBets, 1);
    expect(first.returnedCredits, 45);
    final storedFight = await MmaRepository(database).fightById(fightId);
    expect(storedFight?.resultStatus, FightResultStatus.completed);
    expect(storedFight?.winnerId, fighterAId);
    expect(storedFight?.resultMethod, 'KO/TKO');
    expect(storedFight?.resultRound, 2);
    expect(storedFight?.resultDurationSeconds, 240);
    expect(
      (await bettingService.marketsForFight(fightId)).single.status,
      BetMarketStatus.closed,
    );

    final retry = await resultService.recordResult(draft);
    expect(retry.wasAlreadyProcessed, isTrue);
    expect(retry.processedBets, 2);
    expect(retry.returnedCredits, 45);

    final db = await database.database;
    final balances = await db.query(
      'users',
      columns: ['id', 'credits'],
      where: 'id IN (?, ?)',
      whereArgs: [user.id, otherUser.id],
    );
    expect(balances.firstWhere((row) => row['id'] == user.id)['credits'], 120);
    expect(
      balances.firstWhere((row) => row['id'] == otherUser.id)['credits'],
      75,
    );
    expect(await db.query('bet_settlements'), hasLength(2));
    expect(
      await db.query(
        'credit_movements',
        where: 'user_id = ? AND type = ?',
        whereArgs: [user.id, 'winning_return'],
      ),
      hasLength(1),
    );
    expect(
      await db.query('bets', where: 'id = ?', whereArgs: [winnerBet.id]),
      hasLength(1),
    );
    final winnerHistory = await bettingService.betsForUser(user.id);
    expect(winnerHistory.single.status, BetStatus.winner);
    expect(winnerHistory.single.settledCredits, 45);

    await expectLater(
      resultService.recordResult(
        FightResultDraft(
          fightId: fightId,
          status: FightResultStatus.completed,
          winnerId: fighterBId,
          winningOptionsByMarketId: {market.id: market.options.last.id},
        ),
      ),
      throwsA(
        isA<FightResultException>().having(
          (error) => error.failure,
          'failure',
          FightResultFailure.alreadySettled,
        ),
      ),
    );
    expect(await db.query('bet_settlements'), hasLength(2));
    expect(
      await db.query('bets', where: 'id = ?', whereArgs: [loserBet.id]),
      hasLength(1),
    );
  });

  test('cancelled fight refunds stake and records cancellation once', () async {
    await _placeBet(bettingService, user.id, market, market.options.first);
    await _makeAdminAndLogin(database, authService, user);

    final draft = FightResultDraft(
      fightId: fightId,
      status: FightResultStatus.cancelled,
    );
    final summary = await resultService.recordResult(draft);
    expect(summary.cancelledBets, 1);
    expect(summary.refundedCredits, 25);
    expect((await creditService.loadWallet(user.id)).balance, 100);

    await resultService.recordResult(draft);
    expect((await creditService.loadWallet(user.id)).balance, 100);
    final history = await bettingService.betsForUser(user.id);
    expect(history.single.status, BetStatus.cancelled);
    expect(history.single.settledCredits, 25);
    expect(
      await (await database.database).query(
        'credit_movements',
        where: 'user_id = ? AND type = ?',
        whereArgs: [user.id, 'cancellation_refund'],
      ),
      hasLength(1),
    );
  });

  test(
    'cancelled market refunds its bets once and cannot be reopened',
    () async {
      await _placeBet(bettingService, user.id, market, market.options.first);
      await _makeAdminAndLogin(database, authService, user);

      final first = await resultService.cancelMarket(market.id);
      expect(first.cancelledBets, 1);
      expect(first.refundedCredits, 25);
      expect((await creditService.loadWallet(user.id)).balance, 100);

      final retry = await resultService.cancelMarket(market.id);
      expect(retry.wasAlreadyProcessed, isTrue);
      expect(retry.refundedCredits, 25);
      expect((await creditService.loadWallet(user.id)).balance, 100);
      expect(
        (await bettingService.marketsForFight(fightId)).single.status,
        BetMarketStatus.cancelled,
      );
      await expectLater(
        bettingService.setMarketOpen(marketId: market.id, isOpen: true),
        throwsA(
          isA<BettingException>().having(
            (error) => error.failure,
            'failure',
            BettingFailure.marketCancelled,
          ),
        ),
      );

      final otherUser = await _register(
        authService,
        'after-market-cancel@example.com',
      );
      await expectLater(
        bettingService.placeBet(
          userId: otherUser.id,
          fightId: fightId,
          marketId: market.id,
          optionId: market.options.first.id,
          stakeCredits: 10,
        ),
        throwsA(
          isA<BettingException>().having(
            (error) => error.failure,
            'failure',
            BettingFailure.marketCancelled,
          ),
        ),
      );
      final movements = await (await database.database).query(
        'credit_movements',
        where: 'user_id = ? AND type = ?',
        whereArgs: [user.id, 'cancellation_refund'],
      );
      expect(movements, hasLength(1));
    },
  );

  test(
    'postponed and no-result fights keep bets pending and close markets',
    () async {
      await _placeBet(bettingService, user.id, market, market.options.first);
      await _makeAdminAndLogin(database, authService, user);

      final postponed = await resultService.recordResult(
        FightResultDraft(fightId: fightId, status: FightResultStatus.postponed),
      );
      expect(postponed.processedBets, 0);
      expect((await creditService.loadWallet(user.id)).balance, 75);
      expect(
        (await bettingService.betsForUser(user.id)).single.status,
        BetStatus.pending,
      );
      expect(
        (await bettingService.marketsForFight(fightId)).single.status,
        BetMarketStatus.closed,
      );

      final otherUser = await _register(
        authService,
        'after-postponement@example.com',
      );
      await expectLater(
        bettingService.placeBet(
          userId: otherUser.id,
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
      await _makeAdminAndLogin(database, authService, user);
      final noResult = await resultService.recordResult(
        FightResultDraft(fightId: fightId, status: FightResultStatus.noResult),
      );
      expect(noResult.processedBets, 0);
      expect(
        (await bettingService.betsForUser(user.id)).single.status,
        BetStatus.pending,
      );
      expect((await creditService.loadWallet(user.id)).balance, 75);
    },
  );

  test('non-admin and inactive accounts cannot register results', () async {
    await expectLater(
      resultService.recordResult(
        FightResultDraft(fightId: fightId, status: FightResultStatus.cancelled),
      ),
      throwsA(
        isA<FightResultException>().having(
          (error) => error.failure,
          'failure',
          FightResultFailure.adminRequired,
        ),
      ),
    );

    await _setRole(database, user.id, UserRole.admin);
    final db = await database.database;
    await db.update(
      'users',
      {'is_active': 0},
      where: 'id = ?',
      whereArgs: [user.id],
    );
    await expectLater(
      resultService.recordResult(
        FightResultDraft(fightId: fightId, status: FightResultStatus.cancelled),
      ),
      throwsA(
        isA<FightResultException>().having(
          (error) => error.failure,
          'failure',
          FightResultFailure.inactiveAccount,
        ),
      ),
    );
    expect(await db.query('fight_results'), isEmpty);
  });

  test(
    'settlement failure rolls back result, bet status, and wallet credit',
    () async {
      await _placeBet(bettingService, user.id, market, market.options.first);
      await _makeAdminAndLogin(database, authService, user);
      final db = await database.database;
      await db.execute('''
      CREATE TRIGGER reject_settlement
      BEFORE INSERT ON bet_settlements
      BEGIN
        SELECT RAISE(ABORT, 'simulated settlement failure');
      END
    ''');

      await expectLater(
        resultService.recordResult(
          FightResultDraft(
            fightId: fightId,
            status: FightResultStatus.completed,
            winnerId: fighterAId,
            winningOptionsByMarketId: {market.id: market.options.first.id},
          ),
        ),
        throwsA(
          isA<FightResultException>().having(
            (error) => error.failure,
            'failure',
            FightResultFailure.storageUnavailable,
          ),
        ),
      );
      expect(await db.query('fight_results'), isEmpty);
      expect((await db.query('bets')).single['status'], 'pending');
      expect((await creditService.loadWallet(user.id)).balance, 75);
      expect(
        await db.query(
          'credit_movements',
          where: 'user_id = ? AND type = ?',
          whereArgs: [user.id, 'winning_return'],
        ),
        isEmpty,
      );
    },
  );
}

Future<AppUser> _register(AuthService authService, String email) {
  return authService.register(
    name: 'Teste',
    email: email,
    password: 'senha-segura-123',
    confirmPassword: 'senha-segura-123',
  );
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

Future<void> _makeAdminAndLogin(
  AppDatabase database,
  AuthService authService,
  AppUser user,
) async {
  await authService.logout();
  await _setRole(database, user.id, UserRole.admin);
  await authService.login(email: user.email, password: 'senha-segura-123');
}

Future<BetRecord> _placeBet(
  BettingService service,
  int userId,
  BetMarket market,
  BetMarketOption option,
) async {
  final bet = await service.placeBet(
    userId: userId,
    fightId: market.fightId,
    marketId: market.id,
    optionId: option.id,
    stakeCredits: 25,
  );
  return bet;
}

Future<({int fightId, int fighterAId, int fighterBId})> _createFight(
  AppDatabase database,
) async {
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
  final fightId = await db.insert('mma_fights', {
    'source': 'manual',
    'event_id': eventId,
    'fighter_a_id': fighterAId,
    'fighter_b_id': fighterBId,
    'starts_at': startsAt,
    'status': 'scheduled',
    'created_at': now,
    'updated_at': now,
  });
  return (fightId: fightId, fighterAId: fighterAId, fighterBId: fighterBId);
}
