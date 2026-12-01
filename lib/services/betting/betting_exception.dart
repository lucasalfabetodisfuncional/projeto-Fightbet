import '../../core/constants/betting_settings.dart';

enum BettingFailure {
  unauthenticated,
  adminRequired,
  inactiveAccount,
  fightNotFound,
  fightStarted,
  fightStartUnavailable,
  marketNotFound,
  marketClosed,
  marketCancelled,
  marketHasBets,
  marketAlreadyExists,
  invalidMarket,
  invalidStake,
  stakeBelowMinimum,
  stakeAboveMaximum,
  optionUnavailable,
  oddsUnavailable,
  duplicateBet,
  idempotencyConflict,
  insufficientBalance,
  accountNotFound,
  storageUnavailable,
}

class BettingException implements Exception {
  const BettingException(this.failure, this.message, {this.availableBalance});

  final BettingFailure failure;
  final String message;
  final int? availableBalance;

  factory BettingException.forFailure(
    BettingFailure failure, {
    int? availableBalance,
  }) {
    final message = switch (failure) {
      BettingFailure.unauthenticated =>
        'Entre ou crie uma conta para realizar e consultar palpites.',
      BettingFailure.adminRequired =>
        'Ação restrita a uma conta ativa de Administrador.',
      BettingFailure.inactiveAccount =>
        'Esta conta está inativa e não pode realizar palpites.',
      BettingFailure.fightNotFound => 'O confronto não foi encontrado.',
      BettingFailure.fightStarted =>
        'O mercado foi bloqueado porque a luta começou ou não está agendada.',
      BettingFailure.fightStartUnavailable =>
        'Não é possível confirmar o horário de início desta luta.',
      BettingFailure.marketNotFound => 'O mercado não foi encontrado.',
      BettingFailure.marketClosed => 'Este mercado está fechado para palpites.',
      BettingFailure.marketCancelled =>
        'Este mercado foi cancelado e não pode ser reaberto.',
      BettingFailure.marketHasBets =>
        'Este mercado possui palpites e suas opções não podem ser alteradas.',
      BettingFailure.marketAlreadyExists =>
        'Já existe um mercado deste tipo para este confronto.',
      BettingFailure.invalidMarket =>
        'Informe título, ao menos duas opções únicas e cotações válidas.',
      BettingFailure.invalidStake => 'Informe um valor inteiro válido.',
      BettingFailure.stakeBelowMinimum =>
        'O palpite mínimo é de '
            '${BettingSettings.minimumStakeCredits} créditos simulados.',
      BettingFailure.stakeAboveMaximum =>
        'O palpite máximo é de '
            '${BettingSettings.maximumStakeCredits} créditos simulados.',
      BettingFailure.optionUnavailable =>
        'A opção selecionada não está disponível.',
      BettingFailure.oddsUnavailable =>
        'Esta opção não possui cotação disponível e não pode receber palpites.',
      BettingFailure.duplicateBet =>
        'Já existe um palpite neste mercado. Consulte seu histórico antes de '
            'tentar novamente.',
      BettingFailure.idempotencyConflict =>
        'A referência de confirmação já foi usada com dados diferentes. '
            'Consulte seu histórico de palpites.',
      BettingFailure.insufficientBalance =>
        'Saldo insuficiente. Disponível: '
            '${availableBalance ?? 0} créditos simulados.',
      BettingFailure.accountNotFound =>
        'A conta vinculada ao palpite não foi encontrada.',
      BettingFailure.storageUnavailable =>
        'Não foi possível confirmar o palpite. Confira o histórico antes de '
            'tentar novamente para evitar uma operação duplicada.',
    };
    return BettingException(
      failure,
      message,
      availableBalance: availableBalance,
    );
  }
}
