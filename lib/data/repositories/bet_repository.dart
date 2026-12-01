import 'package:sqflite/sqflite.dart';

import '../database/app_database.dart';
import '../../models/bet_market.dart';
import '../../models/bet_record.dart';
import '../../models/credit_movement.dart';
import '../../models/fight_result.dart';
import '../../data/repositories/credit_repository.dart';

/// Lê mercados e confirma palpites junto com a reserva de créditos.
class BetRepository {
  const BetRepository(this._appDatabase, this._creditRepository);

  final AppDatabase _appDatabase;
  final CreditRepository _creditRepository;

  Future<List<BetMarket>> marketsForFight(int fightId) async {
    final database = await _appDatabase.database;
    final rows = await database.rawQuery(
      '''
      SELECT m.*, CASE WHEN c.market_id IS NULL THEN m.status ELSE 'cancelled'
        END AS display_status
      FROM bet_markets AS m
      LEFT JOIN market_cancellations AS c ON c.market_id = m.id
      WHERE m.fight_id = ?
      ORDER BY m.created_at, m.id
      ''',
      [fightId],
    );
    final markets = <BetMarket>[];
    for (final row in rows) {
      final options = await database.query(
        'bet_market_options',
        where: 'market_id = ?',
        whereArgs: [row['id']],
        orderBy: 'sort_order, id',
      );
      markets.add(
        BetMarket.fromMap(
          row,
          options: options.map(BetMarketOption.fromMap).toList(growable: false),
        ),
      );
    }
    return List.unmodifiable(markets);
  }

  Future<List<BetRecord>> betsForUser(int userId, {BetStatus? status}) async {
    final database = await _appDatabase.database;
    final rows = await database.rawQuery('''
      SELECT b.*, s.credits AS settlement_credits, s.settled_at
      FROM bets AS b
      LEFT JOIN bet_settlements AS s ON s.bet_id = b.id
      WHERE b.user_id = ?${status == null ? '' : ' AND b.status = ?'}
      ORDER BY b.created_at DESC, b.id DESC
      ''', status == null ? [userId] : [userId, status.databaseValue]);
    return rows.map(BetRecord.fromMap).toList(growable: false);
  }

  Future<BetMarket> saveMarket(BetMarketDraft draft) async {
    final database = await _appDatabase.database;
    return database.transaction((transaction) async {
      if (draft.status == BetMarketStatus.open) {
        await _ensureFightAccepting(transaction, draft.fightId);
      } else {
        final fightRows = await transaction.query(
          'mma_fights',
          columns: ['id'],
          where: 'id = ?',
          whereArgs: [draft.fightId],
          limit: 1,
        );
        if (fightRows.isEmpty) {
          throw const BetRepositoryException.fightNotFound();
        }
      }

      final now = DateTime.now().toUtc().toIso8601String();
      final int marketId;
      if (draft.id == null) {
        marketId = await transaction.insert('bet_markets', {
          'fight_id': draft.fightId,
          'market_type': draft.type.databaseValue,
          'title': draft.title.trim(),
          'status': draft.status.databaseValue,
          'created_at': now,
          'updated_at': now,
        });
      } else {
        final cancelled = await transaction.query(
          'market_cancellations',
          columns: ['market_id'],
          where: 'market_id = ?',
          whereArgs: [draft.id],
          limit: 1,
        );
        if (cancelled.isNotEmpty) {
          throw const BetRepositoryException.marketCancelled();
        }
        final existing = await transaction.query(
          'bet_markets',
          columns: ['id'],
          where: 'id = ? AND fight_id = ?',
          whereArgs: [draft.id, draft.fightId],
          limit: 1,
        );
        if (existing.isEmpty) {
          throw const BetRepositoryException.marketNotFound();
        }
        final placedBets = await transaction.rawQuery(
          'SELECT COUNT(*) AS count FROM bets WHERE market_id = ?',
          [draft.id],
        );
        if (placedBets.single['count']! as int > 0) {
          throw const BetRepositoryException.marketHasBets();
        }
        marketId = draft.id!;
        await transaction.update(
          'bet_markets',
          {
            'market_type': draft.type.databaseValue,
            'title': draft.title.trim(),
            'status': draft.status.databaseValue,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [marketId],
        );
        await transaction.delete(
          'bet_market_options',
          where: 'market_id = ?',
          whereArgs: [marketId],
        );
      }

      for (var index = 0; index < draft.options.length; index++) {
        final option = draft.options[index];
        await transaction.insert('bet_market_options', {
          'market_id': marketId,
          'label': option.label.trim(),
          'odds': option.odds,
          'sort_order': index,
          'is_active': 1,
        });
      }
      return _marketForId(transaction, marketId);
    });
  }

  Future<void> setMarketOpen({
    required int marketId,
    required bool isOpen,
  }) async {
    final database = await _appDatabase.database;
    await database.transaction((transaction) async {
      final rows = await transaction.query(
        'bet_markets',
        columns: ['fight_id'],
        where: 'id = ?',
        whereArgs: [marketId],
        limit: 1,
      );
      if (rows.isEmpty) throw const BetRepositoryException.marketNotFound();
      final cancelled = await transaction.query(
        'market_cancellations',
        columns: ['market_id'],
        where: 'market_id = ?',
        whereArgs: [marketId],
        limit: 1,
      );
      if (isOpen && cancelled.isNotEmpty) {
        throw const BetRepositoryException.marketCancelled();
      }
      if (isOpen) {
        await _ensureFightAccepting(
          transaction,
          rows.single['fight_id']! as int,
        );
      }
      await transaction.update(
        'bet_markets',
        {
          'status': isOpen
              ? BetMarketStatus.open.databaseValue
              : BetMarketStatus.closed.databaseValue,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [marketId],
      );
    });
  }

  Future<BetRecord> placeBet({
    required int userId,
    required int fightId,
    required int marketId,
    required int optionId,
    required int stakeCredits,
    required String idempotencyKey,
  }) async {
    final database = await _appDatabase.database;
    return database.transaction((transaction) async {
      // Repetir a confirmação idêntica retorna o palpite existente, sem novo débito.
      final sameOperation = await transaction.query(
        'bets',
        where: 'user_id = ? AND idempotency_key = ?',
        whereArgs: [userId, idempotencyKey],
        limit: 1,
      );
      if (sameOperation.isNotEmpty) {
        final existingBet = BetRecord.fromMap(sameOperation.single);
        if (!_sameBetRequest(
          existingBet,
          fightId: fightId,
          marketId: marketId,
          optionId: optionId,
          stakeCredits: stakeCredits,
        )) {
          throw const BetRepositoryException.duplicateBet();
        }
        return existingBet;
      }

      final existingMarketBet = await transaction.query(
        'bets',
        where: 'user_id = ? AND market_id = ?',
        whereArgs: [userId, marketId],
        limit: 1,
      );
      if (existingMarketBet.isNotEmpty) {
        final existingBet = BetRecord.fromMap(existingMarketBet.single);
        if (_sameBetRequest(
          existingBet,
          fightId: fightId,
          marketId: marketId,
          optionId: optionId,
          stakeCredits: stakeCredits,
        )) {
          return existingBet;
        }
        throw const BetRepositoryException.duplicateBet();
      }

      final fightRows = await transaction.rawQuery(
        '''
        SELECT
          fights.id,
          fights.status,
          fights.starts_at,
          fight_results.status AS result_status,
          fighter_a.name AS fighter_a_name,
          fighter_b.name AS fighter_b_name
        FROM mma_fights AS fights
        LEFT JOIN fight_results ON fight_results.fight_id = fights.id
        INNER JOIN mma_fighters AS fighter_a ON fighter_a.id = fights.fighter_a_id
        INNER JOIN mma_fighters AS fighter_b ON fighter_b.id = fights.fighter_b_id
        WHERE fights.id = ?
        LIMIT 1
        ''',
        [fightId],
      );
      if (fightRows.isEmpty) throw const BetRepositoryException.fightNotFound();
      _ensureFightRowAccepting(fightRows.single);

      final marketRows = await transaction.rawQuery(
        '''
        SELECT m.*, c.market_id AS cancelled_market_id
        FROM bet_markets AS m
        LEFT JOIN market_cancellations AS c ON c.market_id = m.id
        WHERE m.id = ? AND m.fight_id = ?
        LIMIT 1
        ''',
        [marketId, fightId],
      );
      if (marketRows.isEmpty) {
        throw const BetRepositoryException.marketNotFound();
      }
      if (marketRows.single['cancelled_market_id'] != null) {
        throw const BetRepositoryException.marketCancelled();
      }
      if (marketRows.single['status'] != BetMarketStatus.open.databaseValue) {
        throw const BetRepositoryException.marketClosed();
      }

      final optionRows = await transaction.query(
        'bet_market_options',
        where: 'id = ? AND market_id = ? AND is_active = 1',
        whereArgs: [optionId, marketId],
        limit: 1,
      );
      if (optionRows.isEmpty) {
        throw const BetRepositoryException.optionUnavailable();
      }
      final option = optionRows.single;
      final oddsValue = option['odds'] as num?;
      if (oddsValue == null || !oddsValue.isFinite || oddsValue <= 1) {
        throw const BetRepositoryException.oddsUnavailable();
      }

      final userRows = await transaction.query(
        'users',
        columns: ['credits', 'is_active'],
        where: 'id = ?',
        whereArgs: [userId],
        limit: 1,
      );
      if (userRows.isEmpty) {
        throw const BetRepositoryException.accountNotFound();
      }
      if (userRows.single['is_active'] != 1) {
        throw const BetRepositoryException.inactiveAccount();
      }
      final availableBalance = userRows.single['credits']! as int;
      if (availableBalance < stakeCredits) {
        throw BetRepositoryException.insufficientBalance(availableBalance);
      }

      final operationKey = 'bet-reservation:$userId:$marketId';
      // A reserva e o palpite são atômicos: falha em qualquer etapa desfaz ambos.
      final orphanedMovement = await transaction.query(
        'credit_movements',
        columns: ['id'],
        where: 'user_id = ? AND operation_key = ?',
        whereArgs: [userId, operationKey],
        limit: 1,
      );
      if (orphanedMovement.isNotEmpty) {
        throw const BetRepositoryException.idempotencyConflict();
      }
      await _creditRepository.recordMovementInTransaction(
        transaction: transaction,
        userId: userId,
        type: CreditMovementType.stakeReservation,
        amount: stakeCredits,
        operationKey: operationKey,
        description: 'Reserva de créditos para palpite',
      );

      final fight = fightRows.single;
      final market = marketRows.single;
      // Guarda a cotação vigente no palpite, mesmo que o mercado mude depois.
      final estimatedReturn =
          (stakeCredits * oddsValue.toDouble() * 100).round() / 100;
      final betId = await transaction.insert('bets', {
        'user_id': userId,
        'fight_id': fightId,
        'market_id': marketId,
        'option_id': optionId,
        'fight_label':
            '${fight['fighter_a_name']} x ${fight['fighter_b_name']}',
        'market_title': market['title'],
        'option_label': option['label'],
        'stake_credits': stakeCredits,
        'odds': oddsValue,
        'estimated_return': estimatedReturn,
        'status': BetStatus.pending.databaseValue,
        'idempotency_key': 'bet:$userId:$marketId',
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
      final betRows = await transaction.query(
        'bets',
        where: 'id = ?',
        whereArgs: [betId],
        limit: 1,
      );
      return BetRecord.fromMap(betRows.single);
    });
  }

  Future<BetMarket> _marketForId(
    DatabaseExecutor database,
    int marketId,
  ) async {
    final rows = await database.rawQuery(
      '''
      SELECT m.*, CASE WHEN c.market_id IS NULL THEN m.status ELSE 'cancelled'
        END AS display_status
      FROM bet_markets AS m
      LEFT JOIN market_cancellations AS c ON c.market_id = m.id
      WHERE m.id = ?
      LIMIT 1
      ''',
      [marketId],
    );
    if (rows.isEmpty) throw const BetRepositoryException.marketNotFound();
    final options = await database.query(
      'bet_market_options',
      where: 'market_id = ?',
      whereArgs: [marketId],
      orderBy: 'sort_order, id',
    );
    return BetMarket.fromMap(
      rows.single,
      options: options.map(BetMarketOption.fromMap).toList(growable: false),
    );
  }

  Future<void> _ensureFightAccepting(
    DatabaseExecutor database,
    int fightId,
  ) async {
    final rows = await database.query(
      'mma_fights',
      columns: ['status', 'starts_at'],
      where: 'id = ?',
      whereArgs: [fightId],
      limit: 1,
    );
    if (rows.isEmpty) throw const BetRepositoryException.fightNotFound();
    final resultRows = await database.query(
      'fight_results',
      columns: ['status'],
      where: 'fight_id = ?',
      whereArgs: [fightId],
      limit: 1,
    );
    _ensureFightRowAccepting({
      ...rows.single,
      'result_status': resultRows.isEmpty ? null : resultRows.single['status'],
    });
  }

  void _ensureFightRowAccepting(Map<String, Object?> fight) {
    final resultStatus = fight['result_status'];
    if (resultStatus != null &&
        resultStatus != FightResultStatus.scheduled.databaseValue) {
      throw const BetRepositoryException.fightStarted();
    }
    if (fight['status'] != 'scheduled') {
      throw const BetRepositoryException.fightStarted();
    }
    final startsAtValue = fight['starts_at'] as String?;
    final startsAt = startsAtValue == null
        ? null
        : DateTime.tryParse(startsAtValue);
    if (startsAt == null) {
      throw const BetRepositoryException.fightStartUnavailable();
    }
    if (!startsAt.isAfter(DateTime.now())) {
      throw const BetRepositoryException.fightStarted();
    }
  }

  bool _sameBetRequest(
    BetRecord bet, {
    required int fightId,
    required int marketId,
    required int optionId,
    required int stakeCredits,
  }) {
    return bet.fightId == fightId &&
        bet.marketId == marketId &&
        bet.optionId == optionId &&
        bet.stakeCredits == stakeCredits;
  }
}

enum BetRepositoryFailure {
  fightNotFound,
  fightStarted,
  fightStartUnavailable,
  marketNotFound,
  marketClosed,
  marketCancelled,
  marketHasBets,
  optionUnavailable,
  oddsUnavailable,
  duplicateBet,
  idempotencyConflict,
  insufficientBalance,
  accountNotFound,
  inactiveAccount,
}

class BetRepositoryException implements Exception {
  const BetRepositoryException(this.failure, {this.availableBalance});

  final BetRepositoryFailure failure;
  final int? availableBalance;

  const BetRepositoryException.fightNotFound()
    : this(BetRepositoryFailure.fightNotFound);
  const BetRepositoryException.fightStarted()
    : this(BetRepositoryFailure.fightStarted);
  const BetRepositoryException.fightStartUnavailable()
    : this(BetRepositoryFailure.fightStartUnavailable);
  const BetRepositoryException.marketNotFound()
    : this(BetRepositoryFailure.marketNotFound);
  const BetRepositoryException.marketClosed()
    : this(BetRepositoryFailure.marketClosed);
  const BetRepositoryException.marketCancelled()
    : this(BetRepositoryFailure.marketCancelled);
  const BetRepositoryException.marketHasBets()
    : this(BetRepositoryFailure.marketHasBets);
  const BetRepositoryException.optionUnavailable()
    : this(BetRepositoryFailure.optionUnavailable);
  const BetRepositoryException.oddsUnavailable()
    : this(BetRepositoryFailure.oddsUnavailable);
  const BetRepositoryException.duplicateBet()
    : this(BetRepositoryFailure.duplicateBet);
  const BetRepositoryException.idempotencyConflict()
    : this(BetRepositoryFailure.idempotencyConflict);
  const BetRepositoryException.insufficientBalance(int balance)
    : this(BetRepositoryFailure.insufficientBalance, availableBalance: balance);
  const BetRepositoryException.accountNotFound()
    : this(BetRepositoryFailure.accountNotFound);
  const BetRepositoryException.inactiveAccount()
    : this(BetRepositoryFailure.inactiveAccount);
}
