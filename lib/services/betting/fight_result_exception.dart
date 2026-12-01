enum FightResultFailure {
  adminRequired,
  inactiveAccount,
  fightNotFound,
  marketNotFound,
  invalidResult,
  invalidWinner,
  invalidMarketOutcome,
  missingMarketOutcome,
  alreadySettled,
  storageUnavailable,
}

class FightResultException implements Exception {
  const FightResultException(this.failure, this.message);

  final FightResultFailure failure;
  final String message;

  factory FightResultException.forFailure(FightResultFailure failure) {
    final message = switch (failure) {
      FightResultFailure.adminRequired =>
        'Ação restrita a uma conta ativa de Administrador.',
      FightResultFailure.inactiveAccount =>
        'Esta conta está inativa e não pode registrar resultados.',
      FightResultFailure.fightNotFound => 'O confronto não foi encontrado.',
      FightResultFailure.marketNotFound => 'O mercado não foi encontrado.',
      FightResultFailure.invalidResult =>
        'Confira a situação e os dados informados para o resultado.',
      FightResultFailure.invalidWinner =>
        'O vencedor deve ser um dos atletas deste confronto.',
      FightResultFailure.invalidMarketOutcome =>
        'A opção selecionada não pertence ao mercado deste confronto.',
      FightResultFailure.missingMarketOutcome =>
        'Selecione a opção vencedora de cada mercado com palpites pendentes.',
      FightResultFailure.alreadySettled =>
        'Este confronto já foi liquidado. O resultado não pode ser alterado '
            'sem um processo administrativo de ajuste.',
      FightResultFailure.storageUnavailable =>
        'Não foi possível registrar o resultado e liquidar os palpites. '
            'Nenhuma alteração parcial foi salva; tente novamente.',
    };
    return FightResultException(failure, message);
  }
}
