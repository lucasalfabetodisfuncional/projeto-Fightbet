import 'package:sqflite/sqflite.dart';

import '../../models/bet_record.dart';
import '../../models/credit_movement.dart';
import '../../models/fight_result.dart';
import '../database/app_database.dart';
import 'credit_repository.dart';

/// Registra resultados e liquida os palpites dentro de transações únicas.
class FightResultRepository {
  const FightResultRepository(this._database, this._creditRepository);

  final AppDatabase _database;
  final CreditRepository _creditRepository;

  Future<FightResult?> resultForFight(int fightId) async {
    final database = await _database.database;
    final rows = await database.query(
      'fight_results',
      where: 'fight_id = ?',
      whereArgs: [fightId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final outcomes = await database.query(
      'fight_result_market_outcomes',
      where: 'fight_id = ?',
      whereArgs: [fightId],
    );
    final settlements = await database.query(
      'bet_settlements',
      columns: ['id'],
      where: 'fight_id = ?',
      whereArgs: [fightId],
      limit: 1,
    );
    return _resultFromRows(
      rows.single,
      outcomes,
      isSettled: settlements.isNotEmpty,
    );
  }

  Future<FightSettlementSummary> recordResult({
    required FightResultDraft draft,
    required int adminUserId,
  }) async {
    final database = await _database.database;
    return database.transaction((transaction) async {
      // Resultado, status dos palpites e ledger só são confirmados em conjunto.
      final fightRows = await transaction.rawQuery(
        '''
        SELECT id, fighter_a_id, fighter_b_id
        FROM mma_fights
        WHERE id = ?
        LIMIT 1
        ''',
        [draft.fightId],
      );
      if (fightRows.isEmpty) {
        throw const FightResultRepositoryException.fightNotFound();
      }

      final fight = fightRows.single;
      final fighterAId = fight['fighter_a_id']! as int;
      final fighterBId = fight['fighter_b_id']! as int;
      if (draft.status == FightResultStatus.completed &&
          draft.winnerId != fighterAId &&
          draft.winnerId != fighterBId) {
        throw const FightResultRepositoryException.invalidWinner();
      }

      final pendingBets = await transaction.rawQuery(
        '''
        SELECT b.*, m.id AS result_market_id, m.title AS result_market_title
        FROM bets AS b
        INNER JOIN bet_markets AS m ON m.id = b.market_id
        WHERE b.fight_id = ? AND b.status = 'pending'
        ORDER BY b.id
        ''',
        [draft.fightId],
      );
      await _validateWinningOptions(
        transaction,
        draft: draft,
        pendingBets: pendingBets,
      );

      final existingResultRows = await transaction.query(
        'fight_results',
        where: 'fight_id = ?',
        whereArgs: [draft.fightId],
        limit: 1,
      );
      final existingOutcomes = existingResultRows.isEmpty
          ? <Map<String, Object?>>[]
          : await transaction.query(
              'fight_result_market_outcomes',
              where: 'fight_id = ?',
              whereArgs: [draft.fightId],
            );
      final existingSettlements = await transaction.query(
        'bet_settlements',
        where: 'fight_id = ?',
        whereArgs: [draft.fightId],
        limit: 1,
      );
      if (existingSettlements.isNotEmpty) {
        // Permite repetir o mesmo envio, mas não reapurar com outro resultado.
        if (!_sameResult(existingResultRows.single, existingOutcomes, draft)) {
          throw const FightResultRepositoryException.alreadySettled();
        }
        return _settlementSummary(
          transaction,
          draft.fightId,
          wasAlreadyProcessed: true,
        );
      }

      final now = DateTime.now().toUtc().toIso8601String();
      final resultValues = <String, Object?>{
        'status': draft.status.databaseValue,
        'winner_id': draft.status == FightResultStatus.completed
            ? draft.winnerId
            : null,
        'result_method': _clean(
          draft.status == FightResultStatus.completed ? draft.method : null,
        ),
        'result_round': draft.status == FightResultStatus.completed
            ? draft.round
            : null,
        'duration_seconds': draft.status == FightResultStatus.completed
            ? draft.durationSeconds
            : null,
        'recorded_by': adminUserId,
        'updated_at': now,
      };
      if (existingResultRows.isEmpty) {
        await transaction.insert('fight_results', {
          'fight_id': draft.fightId,
          ...resultValues,
          'recorded_at': now,
        });
      } else {
        await transaction.update(
          'fight_results',
          resultValues,
          where: 'fight_id = ?',
          whereArgs: [draft.fightId],
        );
      }

      await transaction.delete(
        'fight_result_market_outcomes',
        where: 'fight_id = ?',
        whereArgs: [draft.fightId],
      );
      if (draft.status == FightResultStatus.completed) {
        for (final entry in draft.winningOptionsByMarketId.entries) {
          await transaction.insert('fight_result_market_outcomes', {
            'fight_id': draft.fightId,
            'market_id': entry.key,
            'winning_option_id': entry.value,
          });
        }
      }

      final fightStatus = switch (draft.status) {
        FightResultStatus.scheduled => 'scheduled',
        FightResultStatus.completed => 'completed',
        FightResultStatus.cancelled => 'cancelled',
        FightResultStatus.postponed || FightResultStatus.noResult => 'unknown',
      };
      await transaction.update(
        'mma_fights',
        {
          'status': fightStatus,
          'winner_id': draft.status == FightResultStatus.completed
              ? draft.winnerId
              : null,
          'result_method': _clean(
            draft.status == FightResultStatus.completed ? draft.method : null,
          ),
          'result_round': draft.status == FightResultStatus.completed
              ? draft.round
              : null,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [draft.fightId],
      );

      if (draft.status != FightResultStatus.scheduled) {
        await transaction.update(
          'bet_markets',
          {'status': 'closed', 'updated_at': now},
          where: 'fight_id = ?',
          whereArgs: [draft.fightId],
        );
      }

      var winningBets = 0;
      var losingBets = 0;
      var cancelledBets = 0;
      var returnedCredits = 0;
      var refundedCredits = 0;
      if (draft.status == FightResultStatus.completed ||
          draft.status == FightResultStatus.cancelled) {
        for (final bet in pendingBets) {
          final betId = bet['id']! as int;
          final userId = bet['user_id']! as int;
          final marketId = bet['market_id']! as int;
          final optionId = bet['option_id']! as int;
          final stakeCredits = bet['stake_credits']! as int;
          final settlementKey = 'bet-settlement:$betId';
          final int credits;
          final String outcome;
          final int? winningOptionId;

          if (draft.status == FightResultStatus.cancelled) {
            outcome = BetStatus.cancelled.databaseValue;
            credits = stakeCredits;
            winningOptionId = null;
            await _creditRepository.recordMovementInTransaction(
              transaction: transaction,
              userId: userId,
              type: CreditMovementType.cancellationRefund,
              amount: credits,
              operationKey: settlementKey,
              description: 'Devolução por cancelamento da luta',
              requireActiveAccount: false,
            );
            cancelledBets++;
            refundedCredits += credits;
          } else {
            winningOptionId = draft.winningOptionsByMarketId[marketId]!;
            if (optionId == winningOptionId) {
              outcome = BetStatus.winner.databaseValue;
              credits = ((bet['estimated_return']! as num).toDouble()).round();
              await _creditRepository.recordMovementInTransaction(
                transaction: transaction,
                userId: userId,
                type: CreditMovementType.winningReturn,
                amount: credits,
                operationKey: settlementKey,
                description: 'Retorno de palpite vencedor',
                requireActiveAccount: false,
              );
              winningBets++;
              returnedCredits += credits;
            } else {
              outcome = BetStatus.loser.databaseValue;
              credits = 0;
              losingBets++;
            }
          }

          await transaction.update(
            'bets',
            {'status': outcome},
            where: 'id = ? AND status = ?',
            whereArgs: [betId, BetStatus.pending.databaseValue],
          );
          await transaction.insert('bet_settlements', {
            'bet_id': betId,
            'fight_id': draft.fightId,
            'outcome': outcome,
            'credits': credits,
            'winning_option_id': winningOptionId,
            'operation_key': settlementKey,
            'settled_at': now,
          });
        }
      }

      return FightSettlementSummary(
        processedBets: winningBets + losingBets + cancelledBets,
        winningBets: winningBets,
        losingBets: losingBets,
        cancelledBets: cancelledBets,
        returnedCredits: returnedCredits,
        refundedCredits: refundedCredits,
        wasAlreadyProcessed: false,
      );
    });
  }

  Future<FightSettlementSummary> cancelMarket({
    required int marketId,
    required int adminUserId,
  }) async {
    final database = await _database.database;
    return database.transaction((transaction) async {
      final marketRows = await transaction.query(
        'bet_markets',
        columns: ['id', 'fight_id'],
        where: 'id = ?',
        whereArgs: [marketId],
        limit: 1,
      );
      if (marketRows.isEmpty) {
        throw const FightResultRepositoryException.marketNotFound();
      }
      final fightId = marketRows.single['fight_id']! as int;
      final existingCancellation = await transaction.query(
        'market_cancellations',
        columns: ['market_id'],
        where: 'market_id = ?',
        whereArgs: [marketId],
        limit: 1,
      );
      if (existingCancellation.isNotEmpty) {
        return _marketSettlementSummary(
          transaction,
          marketId,
          wasAlreadyProcessed: true,
        );
      }

      final existingSettlements = await transaction.rawQuery(
        '''
        SELECT COUNT(*) AS count
        FROM bets AS b
        INNER JOIN bet_settlements AS s ON s.bet_id = b.id
        WHERE b.market_id = ?
        ''',
        [marketId],
      );
      if (existingSettlements.single['count']! as int > 0) {
        throw const FightResultRepositoryException.alreadySettled();
      }

      final now = DateTime.now().toUtc().toIso8601String();
      await transaction.insert('market_cancellations', {
        'market_id': marketId,
        'fight_id': fightId,
        'admin_user_id': adminUserId,
        'cancelled_at': now,
      });
      await transaction.update(
        'bet_markets',
        {'status': 'closed', 'updated_at': now},
        where: 'id = ?',
        whereArgs: [marketId],
      );

      final pendingBets = await transaction.query(
        'bets',
        where: 'market_id = ? AND status = ?',
        whereArgs: [marketId, BetStatus.pending.databaseValue],
        orderBy: 'id',
      );
      var refundedCredits = 0;
      for (final bet in pendingBets) {
        final betId = bet['id']! as int;
        final userId = bet['user_id']! as int;
        final stake = bet['stake_credits']! as int;
        final operationKey = 'bet-settlement:$betId';
        await _creditRepository.recordMovementInTransaction(
          transaction: transaction,
          userId: userId,
          type: CreditMovementType.cancellationRefund,
          amount: stake,
          operationKey: operationKey,
          description: 'Devolução por cancelamento de mercado',
          requireActiveAccount: false,
        );
        await transaction.update(
          'bets',
          {'status': BetStatus.cancelled.databaseValue},
          where: 'id = ? AND status = ?',
          whereArgs: [betId, BetStatus.pending.databaseValue],
        );
        await transaction.insert('bet_settlements', {
          'bet_id': betId,
          'fight_id': fightId,
          'outcome': BetStatus.cancelled.databaseValue,
          'credits': stake,
          'winning_option_id': null,
          'operation_key': operationKey,
          'settled_at': now,
        });
        refundedCredits += stake;
      }
      return FightSettlementSummary(
        processedBets: pendingBets.length,
        winningBets: 0,
        losingBets: 0,
        cancelledBets: pendingBets.length,
        returnedCredits: 0,
        refundedCredits: refundedCredits,
        wasAlreadyProcessed: false,
      );
    });
  }

  Future<void> _validateWinningOptions(
    Transaction transaction, {
    required FightResultDraft draft,
    required List<Map<String, Object?>> pendingBets,
  }) async {
    if (draft.status != FightResultStatus.completed) {
      if (draft.winningOptionsByMarketId.isNotEmpty) {
        throw const FightResultRepositoryException.invalidResult();
      }
      return;
    }
    final marketsWithPendingBets = pendingBets
        .map((bet) => bet['result_market_id']! as int)
        .toSet();
    if (!draft.winningOptionsByMarketId.keys.toSet().containsAll(
      marketsWithPendingBets,
    )) {
      throw const FightResultRepositoryException.missingMarketOutcome();
    }
    for (final entry in draft.winningOptionsByMarketId.entries) {
      final options = await transaction.query(
        'bet_market_options',
        columns: ['id'],
        where: 'id = ? AND market_id = ?',
        whereArgs: [entry.value, entry.key],
        limit: 1,
      );
      if (options.isEmpty) {
        throw const FightResultRepositoryException.invalidMarketOutcome();
      }
      final market = await transaction.query(
        'bet_markets',
        columns: ['fight_id'],
        where: 'id = ?',
        whereArgs: [entry.key],
        limit: 1,
      );
      if (market.isEmpty || market.single['fight_id'] != draft.fightId) {
        throw const FightResultRepositoryException.invalidMarketOutcome();
      }
    }
  }

  Future<FightSettlementSummary> _settlementSummary(
    DatabaseExecutor database,
    int fightId, {
    required bool wasAlreadyProcessed,
  }) async {
    final rows = await database.rawQuery(
      '''
      SELECT outcome, COUNT(*) AS count, COALESCE(SUM(credits), 0) AS credits
      FROM bet_settlements
      WHERE fight_id = ?
      GROUP BY outcome
      ''',
      [fightId],
    );
    var winningBets = 0;
    var losingBets = 0;
    var cancelledBets = 0;
    var returnedCredits = 0;
    var refundedCredits = 0;
    for (final row in rows) {
      final count = row['count']! as int;
      final credits = row['credits']! as int;
      switch (row['outcome']) {
        case 'winner':
          winningBets = count;
          returnedCredits = credits;
        case 'loser':
          losingBets = count;
        case 'cancelled':
          cancelledBets = count;
          refundedCredits = credits;
      }
    }
    return FightSettlementSummary(
      processedBets: winningBets + losingBets + cancelledBets,
      winningBets: winningBets,
      losingBets: losingBets,
      cancelledBets: cancelledBets,
      returnedCredits: returnedCredits,
      refundedCredits: refundedCredits,
      wasAlreadyProcessed: wasAlreadyProcessed,
    );
  }

  Future<FightSettlementSummary> _marketSettlementSummary(
    DatabaseExecutor database,
    int marketId, {
    required bool wasAlreadyProcessed,
  }) async {
    final rows = await database.rawQuery(
      '''
      SELECT s.outcome, COUNT(*) AS count,
             COALESCE(SUM(s.credits), 0) AS credits
      FROM bet_settlements AS s
      INNER JOIN bets AS b ON b.id = s.bet_id
      WHERE b.market_id = ?
      GROUP BY s.outcome
      ''',
      [marketId],
    );
    var winningBets = 0;
    var losingBets = 0;
    var cancelledBets = 0;
    var returnedCredits = 0;
    var refundedCredits = 0;
    for (final row in rows) {
      final count = row['count']! as int;
      final credits = row['credits']! as int;
      switch (row['outcome']) {
        case 'winner':
          winningBets = count;
          returnedCredits = credits;
        case 'loser':
          losingBets = count;
        case 'cancelled':
          cancelledBets = count;
          refundedCredits = credits;
      }
    }
    return FightSettlementSummary(
      processedBets: winningBets + losingBets + cancelledBets,
      winningBets: winningBets,
      losingBets: losingBets,
      cancelledBets: cancelledBets,
      returnedCredits: returnedCredits,
      refundedCredits: refundedCredits,
      wasAlreadyProcessed: wasAlreadyProcessed,
    );
  }

  bool _sameResult(
    Map<String, Object?> existing,
    List<Map<String, Object?>> existingOutcomes,
    FightResultDraft draft,
  ) {
    if (existing['status'] != draft.status.databaseValue ||
        existing['winner_id'] !=
            (draft.status == FightResultStatus.completed
                ? draft.winnerId
                : null) ||
        existing['result_method'] !=
            _clean(
              draft.status == FightResultStatus.completed ? draft.method : null,
            ) ||
        existing['result_round'] !=
            (draft.status == FightResultStatus.completed
                ? draft.round
                : null) ||
        existing['duration_seconds'] !=
            (draft.status == FightResultStatus.completed
                ? draft.durationSeconds
                : null)) {
      return false;
    }
    final storedOutcomes = {
      for (final row in existingOutcomes)
        row['market_id']! as int: row['winning_option_id']! as int,
    };
    final requestedOutcomes = draft.status == FightResultStatus.completed
        ? draft.winningOptionsByMarketId
        : const <int, int>{};
    return _sameMap(storedOutcomes, requestedOutcomes);
  }

  bool _sameMap(Map<int, int> first, Map<int, int> second) {
    if (first.length != second.length) return false;
    return first.entries.every((entry) => second[entry.key] == entry.value);
  }

  FightResult _resultFromRows(
    Map<String, Object?> row,
    List<Map<String, Object?>> outcomes, {
    required bool isSettled,
  }) {
    return FightResult(
      fightId: row['fight_id']! as int,
      status: FightResultStatus.fromDatabase(row['status']! as String),
      recordedBy: row['recorded_by']! as int,
      recordedAt: DateTime.parse(row['recorded_at']! as String).toUtc(),
      updatedAt: DateTime.parse(row['updated_at']! as String).toUtc(),
      winnerId: row['winner_id'] as int?,
      method: row['result_method'] as String?,
      round: row['result_round'] as int?,
      durationSeconds: row['duration_seconds'] as int?,
      winningOptionsByMarket: Map.unmodifiable({
        for (final outcome in outcomes)
          outcome['market_id']! as int: outcome['winning_option_id']! as int,
      }),
      isSettled: isSettled,
    );
  }

  static String? _clean(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}

enum FightResultRepositoryFailure {
  fightNotFound,
  marketNotFound,
  invalidResult,
  invalidWinner,
  invalidMarketOutcome,
  missingMarketOutcome,
  alreadySettled,
}

class FightResultRepositoryException implements Exception {
  const FightResultRepositoryException(this.failure);

  final FightResultRepositoryFailure failure;

  const FightResultRepositoryException.fightNotFound()
    : this(FightResultRepositoryFailure.fightNotFound);
  const FightResultRepositoryException.marketNotFound()
    : this(FightResultRepositoryFailure.marketNotFound);
  const FightResultRepositoryException.invalidResult()
    : this(FightResultRepositoryFailure.invalidResult);
  const FightResultRepositoryException.invalidWinner()
    : this(FightResultRepositoryFailure.invalidWinner);
  const FightResultRepositoryException.invalidMarketOutcome()
    : this(FightResultRepositoryFailure.invalidMarketOutcome);
  const FightResultRepositoryException.missingMarketOutcome()
    : this(FightResultRepositoryFailure.missingMarketOutcome);
  const FightResultRepositoryException.alreadySettled()
    : this(FightResultRepositoryFailure.alreadySettled);
}
