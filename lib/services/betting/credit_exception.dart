import '../../core/constants/betting_settings.dart';

enum CreditFailure {
  unauthenticated,
  inactiveAccount,
  accountNotFound,
  invalidAmount,
  belowMinimum,
  aboveMaximum,
  insufficientBalance,
  idempotencyConflict,
  invalidOperationKey,
  invalidDescription,
  initialMovementManagedInternally,
  storageUnavailable,
}

class CreditException implements Exception {
  const CreditException(this.failure, this.message);

  final CreditFailure failure;
  final String message;

  factory CreditException.forFailure(CreditFailure failure) {
    final message = switch (failure) {
      CreditFailure.unauthenticated =>
        'É necessário entrar em uma conta ativa para acessar os créditos.',
      CreditFailure.inactiveAccount =>
        'Esta conta está inativa e não pode acessar créditos.',
      CreditFailure.accountNotFound =>
        'A conta vinculada a esta carteira não foi encontrada.',
      CreditFailure.invalidAmount => 'O valor deve ser maior que zero.',
      CreditFailure.belowMinimum =>
        'O palpite deve usar ao menos '
            '${BettingSettings.minimumStakeCredits} créditos simulados.',
      CreditFailure.aboveMaximum =>
        'O palpite não pode exceder '
            '${BettingSettings.maximumStakeCredits} créditos simulados.',
      CreditFailure.insufficientBalance =>
        'Saldo insuficiente de créditos simulados.',
      CreditFailure.idempotencyConflict =>
        'Esta operação já foi registrada com dados diferentes.',
      CreditFailure.invalidOperationKey =>
        'Informe uma referência válida para a movimentação.',
      CreditFailure.invalidDescription =>
        'Informe a descrição da movimentação.',
      CreditFailure.initialMovementManagedInternally =>
        'O saldo inicial é registrado automaticamente no cadastro.',
      CreditFailure.storageUnavailable =>
        'Não foi possível acessar a carteira local. Tente novamente.',
    };
    return CreditException(failure, message);
  }
}
