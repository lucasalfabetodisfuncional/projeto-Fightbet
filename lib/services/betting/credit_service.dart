import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/constants/betting_settings.dart';
import '../../data/repositories/credit_repository.dart';
import '../../models/credit_movement.dart';
import '../../models/credit_wallet.dart';
import '../auth/auth_exception.dart';
import '../auth/auth_service.dart';
import 'credit_exception.dart';

class CreditService extends ChangeNotifier {
  CreditService(this._repository, this._authService);

  final CreditRepository _repository;
  final AuthService _authService;

  Future<CreditWallet> loadWallet(int userId) async {
    await _requireActiveSession(userId);
    try {
      return await _repository.walletForUser(userId);
    } on CreditRepositoryException catch (error) {
      throw CreditException.forFailure(_mapRepositoryFailure(error.failure));
    } on DatabaseException {
      throw CreditException.forFailure(CreditFailure.storageUnavailable);
    }
  }

  void validateBetStake(int amount) {
    if (amount < BettingSettings.minimumStakeCredits) {
      throw CreditException.forFailure(CreditFailure.belowMinimum);
    }
    if (amount > BettingSettings.maximumStakeCredits) {
      throw CreditException.forFailure(CreditFailure.aboveMaximum);
    }
  }

  void notifyWalletUpdated() {
    notifyListeners();
  }

  Future<CreditWallet> reserveBetCredits({
    required int userId,
    required int amount,
    required String operationKey,
  }) {
    validateBetStake(amount);
    return _recordMovement(
      userId: userId,
      type: CreditMovementType.stakeReservation,
      amount: amount,
      operationKey: operationKey,
      description: 'Reserva de créditos para palpite',
    );
  }

  Future<CreditWallet> recordWinningReturn({
    required int userId,
    required int amount,
    required String operationKey,
  }) {
    return _recordMovement(
      userId: userId,
      type: CreditMovementType.winningReturn,
      amount: amount,
      operationKey: operationKey,
      description: 'Retorno de palpite vencedor',
    );
  }

  Future<CreditWallet> refundCancelledBet({
    required int userId,
    required int amount,
    required String operationKey,
  }) {
    return _recordMovement(
      userId: userId,
      type: CreditMovementType.cancellationRefund,
      amount: amount,
      operationKey: operationKey,
      description: 'Devolução por cancelamento',
    );
  }

  Future<CreditWallet> _recordMovement({
    required int userId,
    required CreditMovementType type,
    required int amount,
    required String operationKey,
    required String description,
  }) async {
    if (amount <= 0) {
      throw CreditException.forFailure(CreditFailure.invalidAmount);
    }
    if (type == CreditMovementType.initialBalance) {
      throw CreditException.forFailure(
        CreditFailure.initialMovementManagedInternally,
      );
    }
    if (operationKey.trim().isEmpty) {
      throw CreditException.forFailure(CreditFailure.invalidOperationKey);
    }
    if (description.trim().isEmpty) {
      throw CreditException.forFailure(CreditFailure.invalidDescription);
    }
    await _requireActiveSession(userId);

    try {
      final wallet = await _repository.recordMovement(
        userId: userId,
        type: type,
        amount: amount,
        operationKey: operationKey.trim(),
        description: description,
      );
      notifyListeners();
      return wallet;
    } on CreditRepositoryException catch (error) {
      throw CreditException.forFailure(_mapRepositoryFailure(error.failure));
    } on DatabaseException {
      throw CreditException.forFailure(CreditFailure.storageUnavailable);
    }
  }

  Future<void> _requireActiveSession(int userId) async {
    try {
      final user = await _authService.restoreSession();
      if (user == null || user.id != userId) {
        throw CreditException.forFailure(CreditFailure.unauthenticated);
      }
    } on AuthException catch (error) {
      final failure = error.failure == AuthFailure.inactiveAccount
          ? CreditFailure.inactiveAccount
          : error.failure == AuthFailure.storageUnavailable
          ? CreditFailure.storageUnavailable
          : CreditFailure.unauthenticated;
      throw CreditException.forFailure(failure);
    }
  }

  CreditFailure _mapRepositoryFailure(CreditRepositoryFailure failure) {
    return switch (failure) {
      CreditRepositoryFailure.accountNotFound => CreditFailure.accountNotFound,
      CreditRepositoryFailure.inactiveAccount => CreditFailure.inactiveAccount,
      CreditRepositoryFailure.insufficientBalance =>
        CreditFailure.insufficientBalance,
      CreditRepositoryFailure.idempotencyConflict =>
        CreditFailure.idempotencyConflict,
    };
  }
}
