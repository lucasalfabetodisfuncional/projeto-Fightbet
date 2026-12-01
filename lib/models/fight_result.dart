enum FightResultStatus {
  scheduled('scheduled', 'Agendado/reagendado'),
  completed('completed', 'Concluído'),
  postponed('postponed', 'Adiado'),
  cancelled('cancelled', 'Cancelado'),
  noResult('no_result', 'Sem resultado');

  const FightResultStatus(this.databaseValue, this.label);

  final String databaseValue;
  final String label;

  static FightResultStatus fromDatabase(String value) {
    return FightResultStatus.values.firstWhere(
      (status) => status.databaseValue == value,
      orElse: () => throw FormatException('Unknown fight result: $value'),
    );
  }
}

class FightResult {
  const FightResult({
    required this.fightId,
    required this.status,
    required this.recordedBy,
    required this.recordedAt,
    required this.updatedAt,
    this.winnerId,
    this.method,
    this.round,
    this.durationSeconds,
    this.winningOptionsByMarket = const {},
    this.isSettled = false,
  });

  final int fightId;
  final FightResultStatus status;
  final int recordedBy;
  final DateTime recordedAt;
  final DateTime updatedAt;
  final int? winnerId;
  final String? method;
  final int? round;
  final int? durationSeconds;
  final Map<int, int> winningOptionsByMarket;
  final bool isSettled;
}

class FightResultDraft {
  const FightResultDraft({
    required this.fightId,
    required this.status,
    this.winnerId,
    this.method,
    this.round,
    this.durationSeconds,
    this.winningOptionsByMarketId = const {},
  });

  final int fightId;
  final FightResultStatus status;
  final int? winnerId;
  final String? method;
  final int? round;
  final int? durationSeconds;
  final Map<int, int> winningOptionsByMarketId;
}

class FightSettlementSummary {
  const FightSettlementSummary({
    required this.processedBets,
    required this.winningBets,
    required this.losingBets,
    required this.cancelledBets,
    required this.returnedCredits,
    required this.refundedCredits,
    required this.wasAlreadyProcessed,
  });

  final int processedBets;
  final int winningBets;
  final int losingBets;
  final int cancelledBets;
  final int returnedCredits;
  final int refundedCredits;
  final bool wasAlreadyProcessed;
}
