import 'package:sqflite/sqflite.dart';

import '../../data/repositories/bet_repository.dart';
import '../../data/repositories/credit_repository.dart';
import '../../models/bet_market.dart';
import '../../models/bet_record.dart';
import '../auth/auth_exception.dart';
import '../auth/auth_service.dart';
import 'betting_exception.dart';
import 'credit_exception.dart';
import 'credit_service.dart';

class BettingService {
  const BettingService(
    this._repository,
    this._authService,
    this._creditService,
  );

  final BetRepository _repository;
  final AuthService _authService;
  final CreditService _creditService;

  Future<List<BetMarket>> marketsForFight(int fightId) async {
    try {
      return await _repository.marketsForFight(fightId);
    } on DatabaseException {
      throw BettingException.forFailure(BettingFailure.storageUnavailable);
    }
  }

  Future<List<BetRecord>> betsForUser(int userId, {BetStatus? status}) async {
    await _requireActiveUser(userId);
    try {
      return await _repository.betsForUser(userId, status: status);
    } on DatabaseException {
      throw BettingException.forFailure(BettingFailure.storageUnavailable);
    }
  }

  Future<BetMarket> saveMarket(BetMarketDraft draft) async {
    _validateMarketDraft(draft);
    await _requireAdmin();
    try {
      return await _repository.saveMarket(draft);
    } on BetRepositoryException catch (error) {
      throw BettingException.forFailure(_mapRepositoryFailure(error.failure));
    } on DatabaseException catch (error) {
      if (error.isUniqueConstraintError()) {
        throw BettingException.forFailure(BettingFailure.marketAlreadyExists);
      }
      throw BettingException.forFailure(BettingFailure.storageUnavailable);
    }
  }

  Future<void> setMarketOpen({
    required int marketId,
    required bool isOpen,
  }) async {
    await _requireAdmin();
    try {
      await _repository.setMarketOpen(marketId: marketId, isOpen: isOpen);
    } on BetRepositoryException catch (error) {
      throw BettingException.forFailure(_mapRepositoryFailure(error.failure));
    } on DatabaseException {
      throw BettingException.forFailure(BettingFailure.storageUnavailable);
    }
  }

  Future<BetRecord> placeBet({
    required int userId,
    required int fightId,
    required int marketId,
    required int optionId,
    required int stakeCredits,
  }) async {
    await _requireActiveUser(userId);
    try {
      _creditService.validateBetStake(stakeCredits);
    } on CreditException catch (error) {
      throw _mapCreditFailure(error);
    }

    try {
      final bet = await _repository.placeBet(
        userId: userId,
        fightId: fightId,
        marketId: marketId,
        optionId: optionId,
        stakeCredits: stakeCredits,
        idempotencyKey: 'bet:$userId:$marketId',
      );
      _creditService.notifyWalletUpdated();
      return bet;
    } on BetRepositoryException catch (error) {
      throw BettingException.forFailure(
        _mapRepositoryFailure(error.failure),
        availableBalance: error.availableBalance,
      );
    } on CreditRepositoryException catch (error) {
      if (error.failure == CreditRepositoryFailure.insufficientBalance) {
        throw BettingException.forFailure(
          BettingFailure.insufficientBalance,
          availableBalance: (await _creditService.loadWallet(userId)).balance,
        );
      }
      if (error.failure == CreditRepositoryFailure.inactiveAccount) {
        throw BettingException.forFailure(BettingFailure.inactiveAccount);
      }
      throw BettingException.forFailure(BettingFailure.storageUnavailable);
    } on DatabaseException catch (error) {
      if (error.isUniqueConstraintError()) {
        throw BettingException.forFailure(BettingFailure.duplicateBet);
      }
      throw BettingException.forFailure(BettingFailure.storageUnavailable);
    }
  }

  void _validateMarketDraft(BetMarketDraft draft) {
    final title = draft.title.trim();
    final optionLabels = draft.options
        .map((option) => option.label.trim().toLowerCase())
        .toList(growable: false);
    final hasInvalidOdds = draft.options.any((option) {
      final odds = option.odds;
      return odds != null && (!odds.isFinite || odds <= 1);
    });
    if (title.isEmpty ||
        draft.options.length < 2 ||
        draft.status == BetMarketStatus.cancelled ||
        optionLabels.any((label) => label.isEmpty) ||
        optionLabels.toSet().length != optionLabels.length ||
        hasInvalidOdds) {
      throw BettingException.forFailure(BettingFailure.invalidMarket);
    }
  }

  Future<void> _requireActiveUser(int userId) async {
    try {
      final user = await _authService.restoreSession();
      if (user == null || user.id != userId) {
        throw BettingException.forFailure(BettingFailure.unauthenticated);
      }
    } on AuthException catch (error) {
      final failure = error.failure == AuthFailure.inactiveAccount
          ? BettingFailure.inactiveAccount
          : error.failure == AuthFailure.storageUnavailable
          ? BettingFailure.storageUnavailable
          : BettingFailure.unauthenticated;
      throw BettingException.forFailure(failure);
    }
  }

  Future<void> _requireAdmin() async {
    try {
      await _authService.requireAdmin();
    } on AuthException catch (error) {
      final failure = error.failure == AuthFailure.inactiveAccount
          ? BettingFailure.inactiveAccount
          : error.failure == AuthFailure.storageUnavailable
          ? BettingFailure.storageUnavailable
          : BettingFailure.adminRequired;
      throw BettingException.forFailure(failure);
    }
  }

  BettingFailure _mapRepositoryFailure(BetRepositoryFailure failure) {
    return switch (failure) {
      BetRepositoryFailure.fightNotFound => BettingFailure.fightNotFound,
      BetRepositoryFailure.fightStarted => BettingFailure.fightStarted,
      BetRepositoryFailure.fightStartUnavailable =>
        BettingFailure.fightStartUnavailable,
      BetRepositoryFailure.marketNotFound => BettingFailure.marketNotFound,
      BetRepositoryFailure.marketClosed => BettingFailure.marketClosed,
      BetRepositoryFailure.marketCancelled => BettingFailure.marketCancelled,
      BetRepositoryFailure.marketHasBets => BettingFailure.marketHasBets,
      BetRepositoryFailure.optionUnavailable =>
        BettingFailure.optionUnavailable,
      BetRepositoryFailure.oddsUnavailable => BettingFailure.oddsUnavailable,
      BetRepositoryFailure.duplicateBet => BettingFailure.duplicateBet,
      BetRepositoryFailure.idempotencyConflict =>
        BettingFailure.idempotencyConflict,
      BetRepositoryFailure.insufficientBalance =>
        BettingFailure.insufficientBalance,
      BetRepositoryFailure.accountNotFound => BettingFailure.accountNotFound,
      BetRepositoryFailure.inactiveAccount => BettingFailure.inactiveAccount,
    };
  }

  BettingException _mapCreditFailure(CreditException error) {
    final failure = switch (error.failure) {
      CreditFailure.unauthenticated => BettingFailure.unauthenticated,
      CreditFailure.inactiveAccount => BettingFailure.inactiveAccount,
      CreditFailure.invalidAmount => BettingFailure.invalidStake,
      CreditFailure.belowMinimum => BettingFailure.stakeBelowMinimum,
      CreditFailure.aboveMaximum => BettingFailure.stakeAboveMaximum,
      CreditFailure.insufficientBalance => BettingFailure.insufficientBalance,
      CreditFailure.storageUnavailable => BettingFailure.storageUnavailable,
      _ => BettingFailure.invalidStake,
    };
    return BettingException(failure, error.message);
  }
}
