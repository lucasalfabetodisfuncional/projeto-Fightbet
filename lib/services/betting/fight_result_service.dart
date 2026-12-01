import 'package:sqflite/sqflite.dart';

import '../../data/repositories/fight_result_repository.dart';
import '../../data/repositories/credit_repository.dart';
import '../../models/app_user.dart';
import '../../models/fight_result.dart';
import '../auth/auth_exception.dart';
import '../auth/auth_service.dart';
import 'credit_service.dart';
import 'fight_result_exception.dart';

class FightResultService {
  const FightResultService(
    this._repository,
    this._authService,
    this._creditService,
  );

  final FightResultRepository _repository;
  final AuthService _authService;
  final CreditService _creditService;

  Future<FightResult?> resultForFight(int fightId) async {
    try {
      return await _repository.resultForFight(fightId);
    } on DatabaseException {
      throw FightResultException.forFailure(
        FightResultFailure.storageUnavailable,
      );
    }
  }

  Future<FightSettlementSummary> recordResult(FightResultDraft draft) async {
    final admin = await _requireAdmin();
    _validate(draft);
    try {
      final summary = await _repository.recordResult(
        draft: draft,
        adminUserId: admin.id,
      );
      if (summary.returnedCredits > 0 || summary.refundedCredits > 0) {
        _creditService.notifyWalletUpdated();
      }
      return summary;
    } on FightResultRepositoryException catch (error) {
      throw FightResultException.forFailure(_mapFailure(error.failure));
    } on CreditRepositoryException {
      throw FightResultException.forFailure(
        FightResultFailure.storageUnavailable,
      );
    } on DatabaseException {
      throw FightResultException.forFailure(
        FightResultFailure.storageUnavailable,
      );
    }
  }

  Future<FightSettlementSummary> cancelMarket(int marketId) async {
    final admin = await _requireAdmin();
    try {
      final summary = await _repository.cancelMarket(
        marketId: marketId,
        adminUserId: admin.id,
      );
      if (summary.refundedCredits > 0) {
        _creditService.notifyWalletUpdated();
      }
      return summary;
    } on FightResultRepositoryException catch (error) {
      throw FightResultException.forFailure(_mapFailure(error.failure));
    } on CreditRepositoryException {
      throw FightResultException.forFailure(
        FightResultFailure.storageUnavailable,
      );
    } on DatabaseException {
      throw FightResultException.forFailure(
        FightResultFailure.storageUnavailable,
      );
    }
  }

  Future<AppUser> _requireAdmin() async {
    try {
      return await _authService.requireAdmin();
    } on AuthException catch (error) {
      final failure = error.failure == AuthFailure.inactiveAccount
          ? FightResultFailure.inactiveAccount
          : error.failure == AuthFailure.storageUnavailable
          ? FightResultFailure.storageUnavailable
          : FightResultFailure.adminRequired;
      throw FightResultException.forFailure(failure);
    }
  }

  void _validate(FightResultDraft draft) {
    if (draft.fightId <= 0 ||
        (draft.round != null && draft.round! <= 0) ||
        (draft.durationSeconds != null && draft.durationSeconds! <= 0)) {
      throw FightResultException.forFailure(FightResultFailure.invalidResult);
    }
    if (draft.status == FightResultStatus.completed && draft.winnerId == null) {
      throw FightResultException.forFailure(FightResultFailure.invalidWinner);
    }
    if (draft.status != FightResultStatus.completed &&
        (draft.winnerId != null ||
            draft.method != null ||
            draft.round != null ||
            draft.durationSeconds != null ||
            draft.winningOptionsByMarketId.isNotEmpty)) {
      throw FightResultException.forFailure(FightResultFailure.invalidResult);
    }
  }

  FightResultFailure _mapFailure(FightResultRepositoryFailure failure) {
    return switch (failure) {
      FightResultRepositoryFailure.fightNotFound =>
        FightResultFailure.fightNotFound,
      FightResultRepositoryFailure.marketNotFound =>
        FightResultFailure.marketNotFound,
      FightResultRepositoryFailure.invalidResult =>
        FightResultFailure.invalidResult,
      FightResultRepositoryFailure.invalidWinner =>
        FightResultFailure.invalidWinner,
      FightResultRepositoryFailure.invalidMarketOutcome =>
        FightResultFailure.invalidMarketOutcome,
      FightResultRepositoryFailure.missingMarketOutcome =>
        FightResultFailure.missingMarketOutcome,
      FightResultRepositoryFailure.alreadySettled =>
        FightResultFailure.alreadySettled,
    };
  }
}
