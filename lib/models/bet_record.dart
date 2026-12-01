enum BetStatus {
  pending('pending', 'Pendente'),
  winner('winner', 'Vencedor'),
  loser('loser', 'Perdedor'),
  cancelled('cancelled', 'Cancelado');

  const BetStatus(this.databaseValue, this.label);

  final String databaseValue;
  final String label;

  static BetStatus fromDatabase(String value) {
    return BetStatus.values.firstWhere(
      (status) => status.databaseValue == value,
      orElse: () => throw FormatException('Unknown bet status: $value'),
    );
  }
}

class BetRecord {
  const BetRecord({
    required this.id,
    required this.userId,
    required this.fightId,
    required this.marketId,
    required this.optionId,
    required this.fightLabel,
    required this.marketTitle,
    required this.optionLabel,
    required this.stakeCredits,
    required this.odds,
    required this.estimatedReturn,
    required this.status,
    required this.idempotencyKey,
    required this.createdAt,
    this.settledCredits,
    this.settledAt,
  });

  final int id;
  final int userId;
  final int fightId;
  final int marketId;
  final int optionId;
  final String fightLabel;
  final String marketTitle;
  final String optionLabel;
  final int stakeCredits;
  final double odds;
  final double estimatedReturn;
  final BetStatus status;
  final String idempotencyKey;
  final DateTime createdAt;
  final int? settledCredits;
  final DateTime? settledAt;

  factory BetRecord.fromMap(Map<String, Object?> map) {
    return BetRecord(
      id: map['id']! as int,
      userId: map['user_id']! as int,
      fightId: map['fight_id']! as int,
      marketId: map['market_id']! as int,
      optionId: map['option_id']! as int,
      fightLabel: map['fight_label']! as String,
      marketTitle: map['market_title']! as String,
      optionLabel: map['option_label']! as String,
      stakeCredits: map['stake_credits']! as int,
      odds: (map['odds']! as num).toDouble(),
      estimatedReturn: (map['estimated_return']! as num).toDouble(),
      status: BetStatus.fromDatabase(map['status']! as String),
      idempotencyKey: map['idempotency_key']! as String,
      createdAt: DateTime.parse(map['created_at']! as String).toUtc(),
      settledCredits: map['settlement_credits'] as int?,
      settledAt: map['settled_at'] == null
          ? null
          : DateTime.parse(map['settled_at']! as String).toUtc(),
    );
  }
}
