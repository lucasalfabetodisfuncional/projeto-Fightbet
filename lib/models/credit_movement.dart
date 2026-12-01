enum CreditMovementType {
  initialBalance('initial_balance', 'Saldo inicial'),
  stakeReservation('stake_reservation', 'Reserva de palpite'),
  winningReturn('winning_return', 'Retorno de palpite vencedor'),
  cancellationRefund('cancellation_refund', 'Devolução por cancelamento');

  const CreditMovementType(this.databaseValue, this.label);

  final String databaseValue;
  final String label;

  int get direction => switch (this) {
    CreditMovementType.stakeReservation => -1,
    _ => 1,
  };

  static CreditMovementType fromDatabase(String value) {
    return CreditMovementType.values.firstWhere(
      (type) => type.databaseValue == value,
      orElse: () => throw FormatException('Unknown credit movement: $value'),
    );
  }
}

class CreditMovement {
  const CreditMovement({
    required this.id,
    required this.type,
    required this.amount,
    required this.balanceAfter,
    required this.operationKey,
    required this.description,
    required this.occurredAt,
  });

  final int id;
  final CreditMovementType type;
  final int amount;
  final int balanceAfter;
  final String operationKey;
  final String description;
  final DateTime occurredAt;

  int get signedAmount => type.direction * amount;

  factory CreditMovement.fromMap(Map<String, Object?> map) {
    return CreditMovement(
      id: map['id']! as int,
      type: CreditMovementType.fromDatabase(map['type']! as String),
      amount: map['amount']! as int,
      balanceAfter: map['balance_after']! as int,
      operationKey: map['operation_key']! as String,
      description: map['description']! as String,
      occurredAt: DateTime.parse(map['occurred_at']! as String).toUtc(),
    );
  }
}
